# The event listing a booker wants moved with their booking, until it has moved.
class AddListingToMoveIdToBookings < ActiveRecord::Migration[8.1]
  def change
    add_column :bookings, :listing_to_move_id, :integer
  end
end
