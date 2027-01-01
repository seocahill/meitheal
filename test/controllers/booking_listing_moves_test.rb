require "test_helper"

class BookingListingMovesTest < ActionDispatch::IntegrationTest
  setup do
    Flipper.enable(:f298_change_booking_date)
    Flipper.enable(:f300_move_event_listing)
    @viewer = users(:viewer)
    @editor = users(:editor)
    @starts_at = 5.weeks.from_now.change(hour: 18)
    @new_start = 7.weeks.from_now.change(hour: 15)
    @booking = book(@viewer, "Opening night", @starts_at, status: :confirmed)
    @listing = Event.create!(user: @viewer, title: "Opening night show", starts_at: @starts_at + 2.hours, published: true)
    sign_in_as(@viewer)
  end

  test "the form asks which listing to move, with nothing chosen for the booker" do
    get new_booking_date_change_path(@booking)
    assert_select "input[type=radio][name='booking[listing_to_move_id]'][required]", count: 2
    assert_select "input[type=radio][value='#{@listing.id}']"
    assert_select "input[type=radio][checked]", count: 0
  end

  test "the form does not ask when the booker has no listing that day" do
    @listing.destroy!
    get new_booking_date_change_path(@booking)
    assert_response :success
    assert_select "input[type=radio]", count: 0
  end

  test "the form says a listing with ticket orders will stay, and does not offer it" do
    order_ticket
    get new_booking_date_change_path(@booking)
    assert_select "input[type=radio]", count: 0
    assert_select "[data-kept-listing='#{@listing.id}']", text: /Opening night show.*keeps its date.*ticket orders/m
  end

  test "the chosen listing moves and the booker is told its new date" do
    ask_for(@new_start, @listing.id)
    assert_equal @new_start + 2.hours, @listing.reload.starts_at
    assert_match "Booking moved to", flash[:notice]
    assert_match "The listing “Opening night show” now shows #{(@new_start + 2.hours).strftime("%a %-d %b, %H:%M")}.", flash[:notice]
  end

  test "choosing to leave listings alone moves only the booking" do
    ask_for(@new_start, "")
    assert_equal @new_start, @booking.reload.starts_at
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
    assert_no_match "listing", flash[:notice]
  end

  test "a listing whose tickets sell after the form opened stays, and the booker is told" do
    order_ticket
    ask_for(@new_start, @listing.id)
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
    assert_match "still shows #{(@starts_at + 2.hours).strftime("%a %-d %b, %H:%M")}", flash[:notice]
    assert_match "ticket orders", flash[:notice]
  end

  test "someone else's listing cannot be moved" do
    @listing.update!(user: @editor)
    ask_for(@new_start, @listing.id)
    assert_equal @new_start, @booking.reload.starts_at
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
  end

  test "a past date shows the form again with the listing still chosen" do
    ask_for(1.day.ago, @listing.id)
    assert_response :unprocessable_entity
    assert_select "input[type=radio][value='#{@listing.id}'][checked]"
  end

  test "moving a listing sends no email" do
    assert_no_enqueued_emails { ask_for(@new_start, @listing.id) }
  end

  test "with the flag off, the form does not ask and a submitted listing is ignored" do
    Flipper.disable(:f300_move_event_listing)
    get new_booking_date_change_path(@booking)
    assert_select "input[type=radio]", count: 0
    ask_for(@new_start, @listing.id)
    assert_equal @new_start, @booking.reload.starts_at
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
    assert_nil @booking.listing_to_move
    assert_no_match "listing", flash[:notice]
  end

  test "an editor sees the listing on the request, and approving moves it" do
    request_taken_date
    assert_match "listing waits too", flash[:notice]

    sign_in_as(@editor)
    get calendar_path
    assert_select "[data-date-change-request='#{@booking.id}']", text: /Also moves the listing “Opening night show”/

    patch booking_date_change_path(@booking)
    assert_equal @new_start + 2.hours, @listing.reload.starts_at
    assert_match "The listing “Opening night show” now shows", flash[:notice]
  end

  test "with decision emails on, approving moves the listing and emails the booker" do
    Flipper.enable(:f234_booking_decision_email)
    request_taken_date
    sign_in_as(@editor)
    assert_enqueued_email_with(BookingMailer, :date_change_approved, args: [ @booking ]) do
      patch booking_date_change_path(@booking)
    end
    assert_equal @new_start + 2.hours, @listing.reload.starts_at
  end

  test "with decision emails on, declining emails the booker and forgets the listing" do
    Flipper.enable(:f234_booking_decision_email)
    request_taken_date
    sign_in_as(@editor)
    assert_enqueued_emails(1) { delete booking_date_change_path(@booking) }
    assert_nil @booking.reload.listing_to_move
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
  end

  test "if tickets sell before approval, the editor and the booker are told the listing stayed" do
    Flipper.enable(:f233_member_bookings)
    request_taken_date
    order_ticket

    sign_in_as(@editor)
    get dashboard_path
    assert_select "[data-date-change-request='#{@booking.id}']", text: /The listing “Opening night show” keeps its date.*ticket orders/m
    patch booking_date_change_path(@booking)
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
    assert_match "still shows", flash[:notice]

    sign_in_as(@viewer)
    get dashboard_path
    assert_select "[data-member-booking='#{@booking.id}']", text: /The listing “Opening night show” still shows .*ticket orders/m
  end

  test "turning the flag off before approval leaves the listing alone and out of sight" do
    Flipper.enable(:f233_member_bookings)
    request_taken_date
    Flipper.disable(:f300_move_event_listing)

    sign_in_as(@editor)
    get calendar_path
    assert_select "[data-date-change-request='#{@booking.id}']", text: /listing/, count: 0
    patch booking_date_change_path(@booking)
    assert_equal "Date change approved.", flash[:notice]
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at

    sign_in_as(@viewer)
    get dashboard_path
    assert_select "[data-member-booking='#{@booking.id}']", text: /listing/, count: 0
  end

  test "withdrawing a request forgets the listing" do
    request_taken_date
    delete booking_date_change_path(@booking)
    assert_nil @booking.reload.listing_to_move
    assert_equal @starts_at + 2.hours, @listing.reload.starts_at
  end

  private

  def request_taken_date
    book(users(:owner), "Life drawing", @new_start)
    ask_for(@new_start, @listing.id)
    assert @booking.reload.date_change_requested?
  end

  def ask_for(starts_at, listing_id)
    post booking_date_change_path(@booking), params: { booking: { requested_starts_at: starts_at, listing_to_move_id: listing_id } }
  end

  def order_ticket
    @listing.tickets.create!(buyer_name: "Áine", buyer_email: "aine@example.com", quantity: 1, amount_cents: 1000, status: :paid)
  end

  def book(user, title, starts_at, **attrs)
    Booking.create!(space: spaces(:front_room), user: user, title: title, starts_at: starts_at, ends_at: starts_at + 2.hours,
                    agree_booking_rules: "1", agree_ethics: "1", **attrs)
  end
end
