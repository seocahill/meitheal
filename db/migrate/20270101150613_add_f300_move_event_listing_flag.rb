# Registers the flag so it appears, switched off, in /flipper.
class AddF300MoveEventListingFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f300_move_event_listing)
  end

  def down
    Flipper.remove(:f300_move_event_listing)
  end
end
