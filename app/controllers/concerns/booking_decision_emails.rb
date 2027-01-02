# Emails a booker when an editor decides on their booking. The flag is checked for the booker, who
# gets the email, so it can be tried on a few people first.
module BookingDecisionEmails
  private

  def send_booking_decision(email)
    email.deliver_later if Flipper.enabled?(:f234_booking_decision_email, @booking.user)
  end
end
