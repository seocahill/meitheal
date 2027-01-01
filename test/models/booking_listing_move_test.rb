require "test_helper"

class BookingListingMoveTest < ActiveSupport::TestCase
  setup do
    @viewer = users(:viewer)
    @starts_at = 5.weeks.from_now.change(hour: 18)
    @new_start = 7.weeks.from_now.change(hour: 15)
    @booking = book(@viewer, @starts_at, status: :confirmed)
    @listing = list("Opening night", @starts_at + 2.hours, doors_at: @starts_at + 1.hour, ends_at: @starts_at + 4.hours)
  end

  test "the listings offered are the booker's own on the booking's days" do
    list("Next day", @starts_at + 1.day)
    list("Someone else's", @starts_at, user: users(:editor))
    assert_equal [ @listing ], @booking.listings.to_a
  end

  test "a chosen listing moves with the booking, keeping its times relative to it" do
    assert @booking.request_date_change(@new_start, listing: @listing)

    @listing.reload
    assert_equal @new_start, @booking.reload.starts_at
    assert_equal @new_start + 2.hours, @listing.starts_at
    assert_equal @new_start + 1.hour, @listing.doors_at
    assert_equal @new_start + 4.hours, @listing.ends_at
    assert_nil @booking.listing_to_move
  end

  test "a listing with no door or end time moves" do
    @listing.update!(doors_at: nil, ends_at: nil)
    @booking.request_date_change(@new_start, listing: @listing)
    assert_equal @new_start + 2.hours, @listing.reload.starts_at
    assert_nil @listing.doors_at
    assert_nil @listing.ends_at
  end

  test "a listing that was not chosen keeps its date" do
    @booking.request_date_change(@new_start)
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
    assert_not @booking.reload.listing_left_behind?
  end

  test "a listing with paid, reserved or unfinished ticket orders keeps its date and is left behind" do
    %i[paid reserved pending].each do |status|
      booking = book(@viewer, @starts_at, status: :confirmed)
      listing = list("Gig #{status}", @starts_at)
      order_ticket(listing, status)

      assert booking.request_date_change(@new_start, listing: listing)
      assert_equal @new_start, booking.reload.starts_at
      assert_equal @starts_at, listing.reload.starts_at
      assert booking.listing_left_behind?
      booking.cancelled!
    end
  end

  test "failed ticket orders do not hold a listing" do
    order_ticket(@listing, :failed)
    @booking.request_date_change(@new_start, listing: @listing)
    assert_equal @new_start + 2.hours, @listing.reload.starts_at
  end

  test "a listing that sells tickets on another site keeps its date" do
    @listing.update!(ticket_url: "https://tickets.example.com/1")
    @booking.request_date_change(@new_start, listing: @listing)
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
    assert @booking.reload.listing_left_behind?
  end

  test "while an editor decides, the listing waits, then moves on approval" do
    request_taken_date
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
    assert_equal @listing, @booking.reload.listing_to_move
    assert_not @booking.listing_left_behind?

    assert @booking.accept_date_change(users(:editor), move_listing: true)
    assert_equal @new_start + 2.hours, @listing.reload.starts_at
    assert_nil @booking.reload.listing_to_move
  end

  test "tickets ordered while an editor decides keep the listing on its date" do
    request_taken_date
    order_ticket(@listing, :paid)

    assert @booking.accept_date_change(users(:editor), move_listing: true)
    assert_equal @new_start, @booking.reload.starts_at
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
    assert @booking.listing_left_behind?
  end

  test "approving without moving listings leaves the listing behind" do
    request_taken_date
    assert @booking.accept_date_change(users(:editor), move_listing: false)
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
    assert @booking.reload.listing_left_behind?
  end

  test "an approval blocked by a linked space moves neither the booking nor the listing" do
    book(users(:owner), @new_start, space: spaces(:whole_building))
    @booking.request_date_change(@new_start, listing: @listing)

    assert_not @booking.accept_date_change(users(:editor), move_listing: true)
    assert_equal @starts_at, @booking.reload.starts_at
    assert_equal @listing, @booking.listing_to_move
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
  end

  test "a listing already moved to another day by hand is not moved again" do
    request_taken_date
    @listing.update!(starts_at: @new_start + 3.hours)

    @booking.accept_date_change(users(:editor), move_listing: true)
    assert_equal @new_start + 3.hours, @listing.reload.starts_at
    assert_not @booking.reload.listing_left_behind?
  end

  test "a listing given to another owner while an editor decides is not moved" do
    request_taken_date
    @listing.update!(user: users(:owner))

    @booking.accept_date_change(users(:editor), move_listing: true)
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
  end

  test "changing the time of a listing while an editor decides keeps the booker's choice" do
    request_taken_date
    @listing.update!(starts_at: @starts_at + 3.hours)

    @booking.reload.accept_date_change(users(:editor), move_listing: true)
    assert_equal @new_start + 3.hours, @listing.reload.starts_at
  end

  test "an editor moving the booking on the edit form leaves the chosen listing behind" do
    request_taken_date
    @booking.update!(starts_at: @new_start + 1.day, ends_at: @new_start + 1.day + 2.hours)
    assert @booking.reload.listing_left_behind?
  end

  test "changing a left-behind listing's date by hand settles it" do
    order_ticket(@listing, :paid)
    @booking.request_date_change(@new_start, listing: @listing)
    @listing.update!(title: "New title")
    assert @booking.reload.listing_left_behind?

    @listing.update!(starts_at: @new_start + 2.hours)
    assert_not @booking.reload.listing_left_behind?
  end

  test "dropping a request forgets the listing" do
    request_taken_date
    @booking.drop_date_change_request!
    assert_nil @booking.reload.requested_starts_at
    assert_nil @booking.listing_to_move
  end

  test "asking for the current date again leaves nothing behind" do
    @booking.request_date_change(@starts_at, listing: @listing)
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
    assert_not @booking.reload.listing_left_behind?
  end

  test "deleting a chosen listing leaves the booking" do
    request_taken_date
    @listing.destroy!
    assert_nil @booking.reload.listing_to_move_id
  end

  private

  def request_taken_date
    book(users(:owner), @new_start)
    assert @booking.request_date_change(@new_start, listing: @listing)
    assert @booking.date_change_requested?
  end

  def list(title, starts_at, user: @viewer, **attrs)
    Event.create!(user: user, title: title, starts_at: starts_at, **attrs)
  end

  def order_ticket(listing, status)
    listing.tickets.create!(buyer_name: "Áine", buyer_email: "aine@example.com", quantity: 1, amount_cents: 1000, status: status)
  end

  def book(user, starts_at, space: spaces(:front_room), **attrs)
    Booking.create!(space: space, user: user, title: "Opening night", starts_at: starts_at, ends_at: starts_at + 2.hours,
                    agree_booking_rules: "1", agree_ethics: "1", **attrs)
  end
end
