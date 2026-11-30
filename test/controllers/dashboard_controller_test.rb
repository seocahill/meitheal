require "test_helper"

class DashboardControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:viewer)
    @event = events(:ticketed_event)
    # Owned by someone else and published, so these test events only surface
    # through the "My Tickets" card, never the viewer's own draft-events card.
    @other_owner = users(:editor)
  end

  test "shows the member's paid tickets for upcoming events" do
    Ticket.create!(event: @event, buyer_name: "Viewer", buyer_email: @user.email_address,
                   quantity: 2, amount_cents: 2000, status: :paid)
    sign_in_as(@user)
    get dashboard_path
    assert_response :success
    assert_match "My Tickets", response.body
    assert_match @event.title, response.body
  end

  test "matches the buyer email case-insensitively" do
    Ticket.create!(event: @event, buyer_name: "Viewer", buyer_email: @user.email_address.upcase,
                   quantity: 1, amount_cents: 1000, status: :paid)
    sign_in_as(@user)
    get dashboard_path
    assert_match @event.title, response.body
  end

  test "does not show tickets bought with a different email" do
    other_event = Event.create!(title: "Someone Else's Gig", starts_at: 1.week.from_now,
                                user: @other_owner, published: true, ticketing_enabled: true, ticket_price_cents: 1000)
    Ticket.create!(event: other_event, buyer_name: "Stranger", buyer_email: "stranger@example.com",
                   quantity: 1, amount_cents: 1000, status: :paid)
    sign_in_as(@user)
    get dashboard_path
    assert_no_match "Someone Else's Gig", response.body
  end

  test "does not show incomplete or pending tickets" do
    pending_event = Event.create!(title: "Unpaid Gig", starts_at: 1.week.from_now,
                                  user: @other_owner, published: true, ticketing_enabled: true, ticket_price_cents: 1000)
    Ticket.create!(event: pending_event, buyer_name: "Viewer", buyer_email: @user.email_address,
                   quantity: 1, amount_cents: 1000, status: :pending)
    sign_in_as(@user)
    get dashboard_path
    assert_no_match "Unpaid Gig", response.body
  end

  test "does not show tickets for past events" do
    past_event = Event.create!(title: "Last Year's Gig", starts_at: 1.week.ago,
                               user: @other_owner, published: true, ticketing_enabled: true, ticket_price_cents: 1000)
    Ticket.create!(event: past_event, buyer_name: "Viewer", buyer_email: @user.email_address,
                   quantity: 1, amount_cents: 1000, status: :paid)
    sign_in_as(@user)
    get dashboard_path
    assert_no_match "Last Year's Gig", response.body
  end

  test "an editor sees which pending bookings are from bookers with unpaid past bookings" do
    Booking.create!(
      space: spaces(:front_room), user: @user, title: "Fringe gig",
      starts_at: 3.weeks.ago, ends_at: 3.weeks.ago + 2.hours,
      status: :confirmed, paid: false,
      agree_booking_rules: "1", agree_ethics: "1"
    )
    sign_in_as(users(:editor))
    get dashboard_path

    assert_select "[data-unpaid-warning]", text: /1 unpaid past booking/
  end

  test "a member's own unpaid bookings reminder no longer says it blocks new bookings" do
    Booking.create!(
      space: spaces(:front_room), user: @user, title: "Fringe gig",
      starts_at: 3.weeks.ago, ends_at: 3.weeks.ago + 2.hours,
      status: :confirmed, paid: false,
      agree_booking_rules: "1", agree_ethics: "1"
    )
    sign_in_as(@user)
    get dashboard_path

    assert_match "Please settle outstanding payments", response.body
    assert_no_match(/before making new bookings/, response.body)
  end

  test "an approved member with no membership can open the dashboard" do
    user = User.create!(email_address: "nomember@example.com", password: "password123", approved: true)
    sign_in_as(user)
    get dashboard_path

    assert_response :success
    assert_match "Complete your profile", response.body
    assert_no_match "Become a full member", response.body
  end

  test "a member with a complete profile and no membership has nothing to get started on" do
    user = User.create!(email_address: "nomember@example.com", password: "password123", approved: true)
    Profile.create!(user: user, name: "No Member", bio: "Painter", visible: true)
    sign_in_as(user)
    get dashboard_path

    assert_response :success
    assert_no_match "Get started", response.body
  end
end
