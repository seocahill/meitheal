class Booking < ApplicationRecord
  belongs_to :space
  belongs_to :user
  belongs_to :approved_by, class_name: "User", optional: true
  # The event listing the booker wants moved with the booking. Cleared once the listing has moved,
  # so a listing still here after the booking moves has been left on its old date.
  belongs_to :listing_to_move, class_name: "Event", optional: true
  has_many :payments, dependent: :nullify

  # Virtual attributes for agreement checkboxes
  attr_accessor :agree_booking_rules, :agree_ethics

  validates :title, presence: true
  validates :starts_at, presence: true
  validates :ends_at, presence: true
  validate :ends_after_starts
  validate :no_overlapping_bookings
  validate :agreements_accepted, on: :create
  validates :requested_starts_at, presence: true, on: :date_change
  validates :requested_starts_at, on: :date_change, allow_nil: true,
            comparison: { greater_than: ->(_booking) { Time.current }, message: "must be in the future" }

  # Moving a booking, by any route, settles a request to move it.
  before_update -> { self.requested_starts_at = nil }, if: :starts_at_changed?

  enum :status, { pending: 0, confirmed: 1, cancelled: 2 }, default: :pending

  scope :confirmed, -> { where(status: :confirmed) }
  scope :upcoming, -> { where("starts_at > ?", Time.current).order(:starts_at) }
  scope :for_date, ->(date) {
    where("starts_at >= ? AND starts_at < ?", date.beginning_of_day, date.end_of_day)
  }
  # Bookings that start on a day in the range; either end may be open.
  scope :starting_within, ->(range) {
    next unless range

    where(starts_at: range.begin&.beginning_of_day..range.end&.end_of_day)
  }
  scope :unpaid, -> { where(paid: false).where.not(status: :cancelled) }
  scope :overdue, -> { where("ends_at < ?", 2.weeks.ago) }
  scope :ended, -> { where("ends_at < ?", Time.current) }
  # Confirmed bookings whose booker has asked for a date that is taken, for an editor to decide.
  scope :with_date_change_request, -> {
    confirmed.where("requested_starts_at > ?", Time.current).order(:requested_starts_at)
  }

  # How many confirmed bookings each of these bookers has had and not paid for, by user id. Editors
  # use it to spot a booker with money outstanding when deciding whether to confirm.
  def self.unpaid_past_counts_for(user_ids)
    confirmed.unpaid.ended.where(user_id: user_ids).group(:user_id).count
  end

  # Whether any part of the booking falls on this day.
  def on_day?(date)
    starts_at.to_date <= date && ends_at.to_date >= date
  end

  def payment_overdue?
    confirmed? && !paid? && ends_at < 2.weeks.ago
  end

  # Completed payments from the booker that can settle this booking: not yet used for
  # another booking and not a membership fee.
  def payment_candidates
    Payment.completed
           .where(membership_id: user.memberships.select(:id), booking_id: nil)
           .where(purpose: [ nil, *Payment.purposes.keys - [ "membership" ] ])
  end

  # Settles the booking with a payment already on file. Raises RecordNotFound unless the
  # payment is one of the candidates.
  def attach_payment!(payment)
    transaction do
      payment_candidates.find(payment.id).update!(booking: self)
      update!(paid: true)
    end
  end

  # Successful SumUp transactions that no payment or ticket accounts for, newest first. The
  # bank account is SumUp's, and its transactions do not say who paid, so these are not
  # limited to the booker.
  def sumup_candidates
    SumupTransaction.unmatched.order(occurred_at: :desc)
  end

  # Settles the booking with a SumUp transaction, recording it as the booker's payment.
  # Raises RecordNotFound unless the transaction is one of the candidates.
  def attach_sumup_transaction!(sumup_transaction)
    transaction do
      received = sumup_candidates.find(sumup_transaction.id)
      settle_with_new_payment!(
        amount_cents: received.amount_cents,
        payment_method: :sumup,
        paid_on: received.occurred_at.to_date,
        notes: received.product_summary,
        sumup_transaction_id: received.transaction_id.presence || received.sumup_id
      )
    end
  end

  # Money received by bank transfer that no payment accounts for, newest first. Like SumUp
  # transactions, these do not say who paid, so they are not limited to the booker.
  def bank_candidates
    BankTransaction.unmatched
  end

  # Settles the booking with a bank transfer, recording it as the booker's payment. Raises
  # RecordNotFound unless the transfer is one of the candidates.
  def attach_bank_transaction!(bank_transaction)
    transaction do
      received = bank_candidates.find(bank_transaction.id)
      payment = settle_with_new_payment!(
        amount_cents: received.amount_cents,
        payment_method: :bank_transfer,
        paid_on: received.occurred_on,
        notes: received.reference
      )
      received.update!(payment: payment)
    end
  end

  # Records an offline payment from the booker and settles the booking.
  def record_payment!(amount_euro:, payment_method:, paid_on: Date.current, notes: nil)
    settle_with_new_payment!(amount_euro: amount_euro, payment_method: payment_method, paid_on: paid_on, notes: notes)
  end

  # Corrects a payment recorded in error. The payments stay on file and can be used again.
  def mark_unpaid!
    transaction do
      payments.update_all(booking_id: nil)
      update!(paid: false)
    end
  end

  def editable_by?(user)
    return false unless user
    self.user == user || user.can_edit?
  end

  def date_changeable_by?(user)
    confirmed? && starts_at.future? && editable_by?(user)
  end

  # The booker's own event listings on the days of the booking. Nothing ties a listing to a
  # booking, so the booker says which one, if any, belongs to it.
  def listings
    user.events.where(starts_at: starts_at.beginning_of_day..ends_at.end_of_day).order(:starts_at)
  end

  # Moves a confirmed booking to a new start, keeping its length, and the given listing with it.
  # If anything else is booked then, both keep their dates and the new one is recorded for an
  # editor to decide. Returns false, with errors, if the new start is missing or past.
  def request_date_change(new_starts_at, listing: nil)
    transaction do
      assign_attributes(requested_starts_at: new_starts_at, listing_to_move: listing)
      next false unless valid?(:date_change)

      requested_date_clashes.none? ? move_to_requested_date(move_listing: true) : save
    end
  end

  def date_change_requested?
    confirmed? && requested_starts_at.present? && requested_starts_at.future?
  end

  def requested_ends_at
    requested_starts_at + (ends_at - starts_at)
  end

  # Bookings in the same space, or one linked to it, at the requested time.
  def requested_date_clashes
    bookings_overlapping(requested_starts_at, requested_ends_at, space_ids: [ space_id, *space.linked_space_ids ])
  end

  # An editor's yes to the requested date. Like confirming, it allows a clash in the same space
  # but not in a linked one: that returns false, with errors.
  def accept_date_change(editor, move_listing: false)
    transaction do
      assign_attributes(approved_by: editor, approved_at: Time.current)
      move_to_requested_date(move_listing: move_listing)
    end
  end

  def drop_date_change_request!
    update!(requested_starts_at: nil, listing_to_move: nil)
  end

  # Whether the booking has moved but the listing the booker wanted moved with it has not.
  def listing_left_behind?
    listing_to_move.present? && requested_starts_at.nil?
  end

  private

  # A chosen listing that is no longer among the booker's listings on the booked days was moved
  # or handed over by hand in the meantime, so there is nothing left to do for it.
  def move_to_requested_date(move_listing:)
    moved_by = requested_starts_at - starts_at
    listing = listings.find_by(id: listing_to_move_id)
    assign_attributes(starts_at: requested_starts_at, ends_at: requested_ends_at, requested_starts_at: nil)
    return false unless save

    update!(listing_to_move: nil) if move_listing && (listing.nil? || listing.move_by(moved_by))
    true
  end

  def bookings_overlapping(from, to, space_ids:)
    overlapping = Booking.where(space_id: space_ids)
      .where.not(status: :cancelled)
      .where("starts_at < ? AND ends_at > ?", to, from)
    persisted? ? overlapping.where.not(id: id) : overlapping
  end

  # The payment sits on the booker's membership, which it does not renew. A booker with no
  # membership gets an associate one.
  def settle_with_new_payment!(**payment_attributes)
    transaction do
      membership = user.memberships.first || user.memberships.create!(membership_type: :associate, starts_on: Date.current)
      payment = payments.create!(
        membership: membership,
        purpose: :booking,
        status: :completed,
        user_email: user.email_address,
        user_name: membership.payer_name,
        description: "Booking: #{title}",
        **payment_attributes
      )
      update!(paid: true)
      payment
    end
  end

  def no_overlapping_bookings
    return if starts_at.blank? || ends_at.blank? || space.blank?

    linked_ids = space.linked_space_ids
    return if linked_ids.empty?

    if bookings_overlapping(starts_at, ends_at, space_ids: linked_ids).exists?
      errors.add(:base, "conflicts with an existing booking on a linked space")
    end
  end

  def ends_after_starts
    return if starts_at.blank? || ends_at.blank?
    if ends_at <= starts_at
      errors.add(:ends_at, "must be after start time")
    end
  end

  def agreements_accepted
    unless agree_booking_rules.to_s == "1"
      errors.add(:agree_booking_rules, "must be accepted")
    end
    unless agree_ethics.to_s == "1"
      errors.add(:agree_ethics, "must be accepted")
    end
  end
end
