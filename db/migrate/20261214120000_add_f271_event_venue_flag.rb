# Registers the flag so it appears, switched off, in /flipper.
class AddF271EventVenueFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f271_event_venue)
  end

  def down
    Flipper.remove(:f271_event_venue)
  end
end
