# Registers the flag so it appears, switched off, in /flipper.
class AddF298ChangeBookingDateFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f298_change_booking_date)
  end

  def down
    Flipper.remove(:f298_change_booking_date)
  end
end
