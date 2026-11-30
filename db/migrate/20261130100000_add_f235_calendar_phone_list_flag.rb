# Registers the flag so it appears, switched off, in /flipper.
class AddF235CalendarPhoneListFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f235_calendar_phone_list)
  end

  def down
    Flipper.remove(:f235_calendar_phone_list)
  end
end
