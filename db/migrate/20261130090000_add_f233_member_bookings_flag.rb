# Registers the flag so it appears, switched off, in /flipper.
class AddF233MemberBookingsFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f233_member_bookings)
  end

  def down
    Flipper.remove(:f233_member_bookings)
  end
end
