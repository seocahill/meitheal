# The start a booker has asked to move a confirmed booking to, while an editor decides.
class AddRequestedStartsAtToBookings < ActiveRecord::Migration[8.1]
  def change
    add_column :bookings, :requested_starts_at, :datetime
  end
end
