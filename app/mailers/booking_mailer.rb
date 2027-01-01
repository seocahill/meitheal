# Tells a booker what an editor decided about their space booking.
class BookingMailer < ApplicationMailer
  helper BookingsHelper

  def confirmed(booking)
    mail_booker booking, subject: "Your booking is confirmed: #{booking.title}"
  end

  def declined(booking)
    mail_booker booking, subject: "Your booking request was declined: #{booking.title}"
  end

  def date_change_approved(booking)
    mail_booker booking, subject: "Your booking has a new date: #{booking.title}"
  end

  # The booking no longer holds the date asked for once it is declined, so it is passed in.
  def date_change_declined(booking, requested_starts_at, requested_ends_at)
    @requested_starts_at = requested_starts_at
    @requested_ends_at = requested_ends_at
    mail_booker booking, subject: "Your date change was declined: #{booking.title}"
  end

  private

  def mail_booker(booking, subject:)
    @booking = booking
    mail to: booking.user.email_address, subject: subject
  end
end
