# Registers the flag so it appears, switched off, in /flipper.
class AddF299MoveEventListingFlag < ActiveRecord::Migration[8.1]
  def up
    Flipper.add(:f299_move_event_listing)
  end

  def down
    Flipper.remove(:f299_move_event_listing)
  end
end
