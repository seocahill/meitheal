# Moving a confirmed booking to another date. A free date takes effect at once; a taken one waits
# for an editor to approve or decline. The booker can have one of their event listings move with it.
class BookingDateChangesController < ApplicationController
  include BookingDecisionEmails

  before_action :set_booking
  before_action :require_date_changeable, only: [ :new, :create ]
  before_action :require_editor, only: [ :update ]
  before_action :require_editable, only: [ :destroy ]

  def new
    @booking.requested_starts_at ||= @booking.starts_at
  end

  def create
    date_change = params.expect(booking: [ :requested_starts_at, :listing_to_move_id ])
    listing = @booking.listings.find_by(id: date_change[:listing_to_move_id]) if moves_listings?

    if @booking.request_date_change(date_change[:requested_starts_at], listing: listing)
      redirect_to_calendar notice: [ date_change_notice, listing_notice(listing) ].compact.join(" ")
    else
      render :new, status: :unprocessable_entity
    end
  end

  def update
    listing = @booking.listing_to_move if moves_listings?

    if !@booking.date_change_requested?
      redirect_to_calendar alert: "There is no date change to approve."
    elsif @booking.accept_date_change(Current.user, move_listing: moves_listings?)
      send_booking_decision(BookingMailer.date_change_approved(@booking))
      redirect_to_calendar notice: [ "Date change approved.", listing_notice(listing) ].compact.join(" ")
    else
      redirect_to calendar_path, alert: "Date not changed: #{@booking.errors.full_messages.to_sentence}."
    end
  end

  def destroy
    if @booking.date_change_requested? && @booking.user != Current.user
      declined = BookingMailer.date_change_declined(@booking, @booking.requested_starts_at, @booking.requested_ends_at)
    end
    @booking.drop_date_change_request!
    send_booking_decision(declined) if declined
    redirect_to_calendar notice: "Date change request removed. The booking keeps its date."
  end

  private

  def set_booking
    @booking = Booking.find(params[:booking_id])
  end

  def require_date_changeable
    unless Flipper.enabled?(:f298_change_booking_date, Current.user) && @booking.date_changeable_by?(Current.user)
      redirect_to root_path, alert: "You can't change the date of this booking."
    end
  end

  def require_editable
    unless @booking.editable_by?(Current.user)
      redirect_to root_path, alert: "You don't have permission to do that."
    end
  end

  def redirect_to_calendar(**flash_message)
    redirect_to calendar_path(month: @booking.starts_at.strftime("%Y-%m")), **flash_message
  end

  def date_change_notice
    if @booking.date_change_requested?
      "Something else is booked then. An editor will decide, and your booking keeps its current date until they do."
    else
      "Booking moved to #{@booking.starts_at.strftime("%a %-d %b, %H:%M")}."
    end
  end

  def moves_listings?
    helpers.moves_listings?(@booking)
  end

  def listing_notice(listing)
    return unless listing

    if @booking.date_change_requested?
      "Your event listing waits too."
    elsif @booking.listing_left_behind?
      helpers.left_behind_listing_message(listing)
    else
      "The listing “#{listing.title}” now shows #{helpers.listing_time(listing.reload)}."
    end
  end
end
