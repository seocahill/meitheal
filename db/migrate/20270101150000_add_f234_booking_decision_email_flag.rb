# Registers the flag so it appears, switched off, in /flipper.
class AddF234BookingDecisionEmailFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f234_booking_decision_email)
  end

  def down
    Flipper.remove(:f234_booking_decision_email)
  end
end
