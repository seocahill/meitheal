# Registers the flag so it appears, switched off, in /flipper.
class AddF270HomeEventsOnPhonesFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f270_home_events_on_phones)
  end

  def down
    Flipper.remove(:f270_home_events_on_phones)
  end
end
