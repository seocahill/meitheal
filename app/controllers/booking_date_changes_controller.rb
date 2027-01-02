# Moving a confirmed booking to another date. A free date takes effect at once; a taken one waits
# for an editor to approve or decline.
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
    if @booking.request_date_change(params.expect(booking: [ :requested_starts_at ])[:requested_starts_at])
      redirect_to_calendar notice: date_change_notice
    else
      render :new, status: :unprocessable_entity
    end
  end

  def update
    if !@booking.date_change_requested?
      redirect_to_calendar alert: "There is no date change to approve."
    elsif @booking.accept_date_change(Current.user)
      send_booking_decision(BookingMailer.date_change_approved(@booking))
      redirect_to_calendar notice: "Date change approved."
    else
      redirect_to calendar_path, alert: "Date not changed: #{@booking.errors.full_messages.to_sentence}."
    end
  end

  def destroy
    if @booking.date_change_requested? && @booking.user != Current.user
      declined = BookingMailer.date_change_declined(@booking, @booking.requested_starts_at, @booking.requested_ends_at)
    end
    @booking.update!(requested_starts_at: nil)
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
end
