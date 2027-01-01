class BookingsController < ApplicationController
  include BookingDecisionEmails

  allow_unauthenticated_access only: [ :calendar ]
  before_action :set_booking, only: [ :edit, :update, :destroy, :confirm, :cancel, :mark_as_paid ]
  before_action :require_editable, only: [ :edit, :update, :destroy ]
  before_action :send_booker_to_date_change, only: [ :edit, :update ]
  before_action :require_editor, only: [ :confirm, :mark_as_paid ]
  before_action :require_cancellable, only: [ :cancel ]
  before_action :require_active_membership, only: [ :new, :create ]

  def calendar
    @month = begin
      params[:month].present? ? Date.strptime(params[:month], "%Y-%m") : Date.current.beginning_of_month
    rescue ArgumentError, Date::Error
      Date.current.beginning_of_month
    end
    # Show both pending and confirmed bookings
    @bookings = Booking.where(status: [ :pending, :confirmed ])
      .where("starts_at < ? AND ends_at > ?", @month.end_of_month.end_of_day, @month.beginning_of_month.beginning_of_day)
      .includes(:space, :user)
      .order(:starts_at)
    @spaces = Space.active.order(:name)

    # For admin: show pending bookings needing confirmation
    if authenticated? && Current.user.can_edit?
      @pending_bookings = Booking.pending.upcoming.includes(:space, :user).limit(10)
      @unpaid_past_counts = Booking.unpaid_past_counts_for(@pending_bookings.map(&:user_id))
      @date_change_requests = Booking.with_date_change_request.includes(:space, :user, :listing_to_move).limit(10)
    end
  end

  def new
    @booking = Booking.new(starts_at: Time.current.noon, ends_at: Time.current.noon + 2.hours)
    @spaces = Space.active.order(:name)
  end

  def create
    @booking = Current.user.bookings.build(booking_params)
    if @booking.save
      redirect_to calendar_path, notice: "Booking request submitted. An admin will confirm it."
    else
      @spaces = Space.active.order(:name)
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @spaces = Space.active.order(:name)
    @users = bookers if Current.user.can_edit?
  end

  def update
    if @booking.update(booking_params)
      redirect_to calendar_path, notice: "Booking updated."
    else
      @spaces = Space.active.order(:name)
      @users = bookers if Current.user.can_edit?
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @booking.destroy
    redirect_to calendar_path, notice: "Booking deleted."
  end

  def confirm
    @booking.update!(status: :confirmed, approved_by: Current.user, approved_at: Time.current)
    send_booking_decision(BookingMailer.confirmed(@booking)) if @booking.saved_change_to_status?
    redirect_to calendar_path, notice: "Booking confirmed."
  end

  def cancel
    @booking.cancelled!
    send_booking_decision(BookingMailer.declined(@booking)) if declined_by_editor?
    redirect_to calendar_path, notice: "Booking cancelled."
  end

  def mark_as_paid
    @booking.update!(paid: true)
    redirect_to calendar_path, notice: "Booking marked as paid"
  end

  private

  # Cancelling a pending booking is an editor saying no to it, unless it is their own.
  def declined_by_editor?
    @booking.saved_change_to_status?(from: "pending") && @booking.user != Current.user
  end

  def set_booking
    @booking = Booking.find(params[:id])
  end

  # Editors can move a booking to whoever is paying for it, e.g. a festival booked by one of its members.
  def booking_params
    permitted = [ :space_id, :title, :description, :starts_at, :ends_at, :agree_booking_rules, :agree_ethics ]
    permitted << :user_id if Current.user.can_edit?
    params.require(:booking).permit(*permitted)
  end

  # Approved members, plus the current booker so the form never silently picks someone else.
  def bookers
    User.where(approved: true).or(User.where(id: @booking.user_id)).order(:email_address)
  end

  def require_editable
    unless @booking.editable_by?(Current.user)
      redirect_to root_path, alert: "You don't have permission to do that."
    end
  end

  # The edit form saves over a clash without asking, so the booker of a confirmed booking changes
  # its date on a page that checks for one. Editors make that call themselves.
  def send_booker_to_date_change
    return if current_user_can_edit? || !@booking.confirmed?
    return unless Flipper.enabled?(:f298_change_booking_date, Current.user)

    redirect_to new_booking_date_change_path(@booking)
  end

  def require_cancellable
    unless @booking.editable_by?(Current.user)
      redirect_to root_path, alert: "You don't have permission to do that."
    end
  end

  def require_active_membership
    if (problem = Current.user.booking_membership_problem)
      redirect_to calendar_path, alert: problem
    end
  end
end
