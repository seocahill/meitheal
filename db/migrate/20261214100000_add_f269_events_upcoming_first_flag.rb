# Registers the flag so it appears, switched off, in /flipper.
class AddF269EventsUpcomingFirstFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f269_events_upcoming_first)
  end

  def down
    Flipper.remove(:f269_events_upcoming_first)
  end
end
