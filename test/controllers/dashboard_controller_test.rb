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

  def book(user, title, starts_at, **attrs)
    Booking.create!(space: spaces(:front_room), user: user, title: title,
                    starts_at: starts_at, ends_at: starts_at + 2.hours,
                    agree_booking_rules: "1", agree_ethics: "1", **attrs)
  end

  test "with f233 on, a member's pending booking shows its space, time, status and change and cancel actions" do
    Flipper.enable(:f233_member_bookings)
    booking = book(@user, "Rehearsal", 1.week.from_now.change(hour: 14))
    sign_in_as(@user)
    get dashboard_path

    assert_select "h3", text: "Your bookings"
    assert_select "[data-member-booking='#{booking.id}']" do
      assert_select "*", text: /Rehearsal/
      assert_select "*", text: /#{spaces(:front_room).name}/
      assert_select "*", text: /14:00–16:00/
      assert_select "span", text: "Pending"
      assert_select "span", text: "Unpaid"
      assert_select "a[href='#{edit_booking_path(booking)}']", text: "Change"
      assert_select "form[action='#{cancel_booking_path(booking)}'][data-turbo-confirm] button", text: "Cancel"
    end
  end

  test "with f233 on, a confirmed booking says to contact us instead of offering change or cancel" do
    Flipper.enable(:f233_member_bookings)
    booking = book(@user, "Opening night", 1.week.from_now.change(hour: 19), status: :confirmed, paid: true)
    sign_in_as(@user)
    get dashboard_path

    assert_select "[data-member-booking='#{booking.id}']" do
      assert_select "span", text: "Confirmed"
      assert_select "span", text: "Paid"
      assert_select "a[href='#{contact_path}']", text: "Contact us to change this"
      assert_select "a[href='#{edit_booking_path(booking)}']", count: 0
      assert_select "form[action='#{cancel_booking_path(booking)}']", count: 0
    end
  end

  test "with f233 on, a booking that runs past midnight shows the day it ends" do
    Flipper.enable(:f233_member_bookings)
    starts_at = 1.week.from_now.change(hour: 22)
    booking = book(@user, "Late session", starts_at)
    sign_in_as(@user)
    get dashboard_path

    assert_select "[data-member-booking='#{booking.id}']", text: /22:00–#{(starts_at + 2.hours).strftime("%a %-d %b")}, 00:00/
  end

  test "with f233 on, cancelled bookings and other people's bookings are not listed" do
    Flipper.enable(:f233_member_bookings)
    book(@user, "Called off", 1.week.from_now.change(hour: 10), status: :cancelled)
    book(@other_owner, "Someone else's session", 2.weeks.from_now.change(hour: 10))
    sign_in_as(@user)
    get dashboard_path

    assert_no_match "Called off", response.body
    assert_no_match "Someone else&#39;s session", response.body
    assert_select "[data-member-booking]", count: 1
    assert_select "[data-member-booking='#{bookings(:pending_booking).id}']"
  end

  test "with f233 off, the upcoming bookings card has no status or actions" do
    booking = book(@user, "Rehearsal", 1.week.from_now.change(hour: 14))
    sign_in_as(@user)
    get dashboard_path

    assert_select "h3", text: "Upcoming bookings"
    assert_match "Rehearsal", response.body
    assert_select "[data-member-booking]", count: 0
    assert_select "a[href='#{edit_booking_path(booking)}']", count: 0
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

  test "with f280 on, each of the member's proposals links to its opportunity" do
    Flipper.enable(:f280_proposal_outcome)
    expired = funding_opportunities(:expired_grant)
    expired.proposals.create!(user: @user, title: "Late Idea", status: :rejected)
    sign_in_as(@user)
    get dashboard_path
    assert_select "a[href=?]", funding_opportunity_path(expired), text: "Late Idea"
  end

  test "with f280 off, the member's proposals are not linked" do
    expired = funding_opportunities(:expired_grant)
    expired.proposals.create!(user: @user, title: "Late Idea", status: :rejected)
    sign_in_as(@user)
    get dashboard_path
    assert_includes response.body, "Late Idea"
    assert_select "a[href=?]", funding_opportunity_path(expired), count: 0
  end
end
