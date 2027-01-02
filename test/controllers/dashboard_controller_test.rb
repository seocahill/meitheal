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

  def sign_up(name, created_at)
    user = User.create!(email_address: "#{name.parameterize}@example.com", password: "password123",
                        approved: false, created_at: created_at)
    Profile.create!(user: user, name: name)
    user
  end

  test "with f253 on, an editor sees the sign-up queue with each name, sign-up date and an Approve button" do
    Flipper.enable(:f253_editor_work_queue)
    applicant = sign_up("Aoife Painter", Time.zone.local(2026, 11, 3, 10))
    sign_in_as(users(:editor))
    get dashboard_path

    assert_select "[data-pending-users]" do
      assert_select "h3", text: "Pending Users"
      assert_select "li", text: /Aoife Painter/
      assert_select "li", text: /Signed up Nov 03, 2026/
      assert_select "form[action='#{approve_admin_user_path(applicant)}'] button", text: "Approve"
      assert_select "a[href='#{admin_users_path(approved: "pending")}']", text: "View all pending sign-ups →"
    end
  end

  test "with f253 on, the sign-up queue shows the true count and links to the full list" do
    Flipper.enable(:f253_editor_work_queue)
    12.times { |i| sign_up("Applicant #{i}", i.days.ago) }
    sign_in_as(users(:editor))
    get dashboard_path

    assert_select "[data-pending-users]" do
      assert_select "[data-pending-count]", text: "12"
      assert_select "li", count: 5
      assert_select "a[href='#{admin_users_path(approved: "pending")}']", text: "Showing 5 of 12"
      assert_select "a", text: "Showing 5 of 12", count: 1
    end
  end

  test "with f253 on, an owner sees the sign-up queue once, among the editorial actions" do
    Flipper.enable(:f253_editor_work_queue)
    sign_up("Aoife Painter", 1.day.ago)
    sign_in_as(users(:owner))
    get dashboard_path

    assert_select "[data-pending-users]", count: 1
    assert_select "[data-editor-actions] [data-pending-users]", count: 1
  end

  test "with f253 on, a member does not see the sign-up queue" do
    Flipper.enable(:f253_editor_work_queue)
    sign_up("Aoife Painter", 1.day.ago)
    sign_in_as(@user)
    get dashboard_path

    assert_select "[data-pending-users]", count: 0
    assert_no_match "Aoife Painter", response.body
  end

  test "with f253 off, an editor does not see the sign-up queue" do
    sign_up("Aoife Painter", 1.day.ago)
    sign_in_as(users(:editor))
    get dashboard_path

    assert_select "[data-pending-users]", count: 0
    assert_no_match "Aoife Painter", response.body
  end

  test "with f253 off, an owner sees the sign-up queue among the admin actions without dates or totals" do
    sign_up("Aoife Painter", Time.zone.local(2026, 11, 3, 10))
    sign_in_as(users(:owner))
    get dashboard_path

    assert_select "[data-pending-users]", count: 1
    assert_select "[data-editor-actions] [data-pending-users]", count: 0
    assert_select "[data-pending-users] li", text: /Aoife Painter/
    assert_select "[data-pending-users] a[href='#{admin_users_path}']", text: "View all users →"
    assert_no_match "Signed up", response.body
    assert_no_match(/Showing \d+ of/, response.body)
  end

  test "with f253 on, pending bookings show the true count and link to the full pending list" do
    Flipper.enable(:f253_editor_work_queue)
    11.times { |i| book(@other_owner, "Session #{i}", (i + 1).days.from_now.change(hour: 9)) }
    sign_in_as(users(:editor))
    get dashboard_path

    assert_select "[data-pending-bookings]" do
      assert_select "[data-pending-count]", text: "12"
      assert_select "li", count: 5
      assert_select "a[href='#{admin_bookings_path(status: "pending")}']", text: "Showing 5 of 12"
    end
  end

  test "with f253 on, each pending booking has Decline next to Confirm" do
    Flipper.enable(:f253_editor_work_queue)
    booking = bookings(:pending_booking)
    sign_in_as(users(:editor))
    get dashboard_path

    assert_select "[data-pending-bookings]" do
      assert_select "form[action='#{confirm_booking_path(booking)}'] button", text: "Confirm"
      assert_select "form[action='#{cancel_booking_path(booking)}'][data-turbo-confirm] button", text: "Decline"
    end
  end

  test "with f253 off, pending bookings have no Decline button or total" do
    11.times { |i| book(@other_owner, "Session #{i}", (i + 1).days.from_now.change(hour: 9)) }
    sign_in_as(users(:editor))
    get dashboard_path

    assert_select "[data-pending-bookings]" do
      assert_select "[data-pending-count]", text: "10"
      assert_select "form[action='#{cancel_booking_path(bookings(:pending_booking))}']", count: 0
    end
    assert_no_match(/Showing \d+ of/, response.body)
  end
end
