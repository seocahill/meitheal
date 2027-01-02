require "test_helper"

class BookingsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:owner)
    @editor = users(:editor)
    @viewer = users(:viewer)
    @space = spaces(:front_room)
    @booking = bookings(:upcoming_booking)
  end

  # Public calendar
  test "calendar shows confirmed bookings to public" do
    get calendar_path(month: @booking.starts_at.strftime("%Y-%m"))
    assert_response :success
    assert_includes response.body, @booking.title
  end

  test "calendar can be filtered by month" do
    get calendar_path(month: 1.month.from_now.strftime("%Y-%m"))
    assert_response :success
  end

  test "calendar with invalid month param falls back to current month" do
    get calendar_path(month: "not-a-date")
    assert_response :success
  end

  test "calendar with overlong month param falls back to current month" do
    get calendar_path(month: "a" * 133)
    assert_response :success
  end

  # Booking management
  test "new requires authentication" do
    get new_booking_path
    assert_redirected_to new_session_path
  end

  test "authenticated user can access new booking form" do
    sign_in_as(@viewer)
    get new_booking_path
    assert_response :success
  end

  test "new booking form defaults starts_at to noon today" do
    sign_in_as(@viewer)
    today = Date.current
    travel_to today.in_time_zone.change(hour: 9, min: 30) do
      get new_booking_path
      assert_response :success
      assert_includes response.body, "#{today.iso8601}T12:00"
    end
  end

  test "new booking form defaults ends_at to 2 hours after noon today" do
    sign_in_as(@viewer)
    today = Date.current
    travel_to today.in_time_zone.change(hour: 9, min: 30) do
      get new_booking_path
      assert_response :success
      assert_includes response.body, "#{today.iso8601}T14:00"
    end
  end

  test "authenticated user can create booking" do
    sign_in_as(@viewer)
    assert_difference "Booking.count" do
      post bookings_path, params: {
        booking: {
          space_id: @space.id,
          title: "New Booking",
          starts_at: 3.weeks.from_now,
          ends_at: 3.weeks.from_now + 2.hours,
          agree_booking_rules: "1",
          agree_ethics: "1"
        }
      }
    end
    assert_redirected_to calendar_path
  end

  test "new booking defaults to pending status" do
    sign_in_as(@viewer)
    post bookings_path, params: {
      booking: {
        space_id: @space.id,
        title: "New Booking",
        starts_at: 3.weeks.from_now,
        ends_at: 3.weeks.from_now + 2.hours,
        agree_booking_rules: "1",
        agree_ethics: "1"
      }
    }
    assert Booking.last.pending?
  end

  test "booking without agreements is rejected" do
    sign_in_as(@viewer)
    assert_no_difference "Booking.count" do
      post bookings_path, params: {
        booking: {
          space_id: @space.id,
          title: "New Booking",
          starts_at: 3.weeks.from_now,
          ends_at: 3.weeks.from_now + 2.hours
        }
      }
    end
    assert_response :unprocessable_entity
  end

  test "booking owner can edit their booking" do
    sign_in_as(@editor)
    get edit_booking_path(@booking)
    assert_response :success
  end

  test "other user cannot edit booking they dont own" do
    sign_in_as(@viewer)
    get edit_booking_path(@booking)
    assert_redirected_to root_path
  end

  test "edit form lets editors choose the booker" do
    sign_in_as(@editor)
    get edit_booking_path(bookings(:pending_booking))
    assert_response :success
    assert_select "select[name='booking[user_id]'] option[selected][value='#{@viewer.id}']"
  end

  test "edit form does not let the booker choose the booker" do
    sign_in_as(@viewer)
    get edit_booking_path(bookings(:pending_booking))
    assert_response :success
    assert_select "select[name='booking[user_id]']", count: 0
  end

  test "editor can reassign the booker" do
    sign_in_as(@editor)
    booking = bookings(:pending_booking)
    patch booking_path(booking), params: { booking: { user_id: @owner.id } }
    assert_redirected_to calendar_path
    assert_equal @owner, booking.reload.user
  end

  test "booker cannot reassign their booking to someone else" do
    sign_in_as(@viewer)
    booking = bookings(:pending_booking)
    patch booking_path(booking), params: { booking: { user_id: @owner.id } }
    assert_equal @viewer, booking.reload.user
  end

  test "a member with overdue unpaid bookings can still request a booking, which stays pending" do
    unpaid_past_booking(@viewer)
    sign_in_as(@viewer)

    assert_difference -> { @viewer.bookings.count }, 1 do
      post bookings_path, params: { booking: {
        space_id: @space.id, title: "Next gig",
        starts_at: 3.weeks.from_now, ends_at: 3.weeks.from_now + 2.hours,
        agree_booking_rules: "1", agree_ethics: "1"
      } }
    end
    assert_redirected_to calendar_path
    assert @viewer.bookings.order(:created_at).last.pending?
  end

  test "the calendar shows the owner that a pending booking's booker has unpaid bookings" do
    unpaid_past_booking(@viewer)
    sign_in_as(@owner)
    get calendar_path(month: bookings(:pending_booking).starts_at.strftime("%Y-%m"))

    assert_select "[data-unpaid-warning]", text: /1 unpaid past booking/
  end

  test "the calendar shows no unpaid warning when the booker is square" do
    sign_in_as(@owner)
    get calendar_path(month: bookings(:pending_booking).starts_at.strftime("%Y-%m"))

    assert_select "[data-unpaid-warning]", count: 0
  end

  test "a member whose annual membership lapsed is told why they cannot book" do
    expired = memberships(:expired_membership)
    sign_in_as(@editor)
    get new_booking_path

    assert_redirected_to calendar_path
    follow_redirect!
    assert_select "[data-membership-required]", text: /expired on #{expired.expires_on.strftime('%-d %B %Y')}/
    assert_select "a[href=?]", new_membership_payment_path(expired), text: /Pay your annual membership/
    assert_select "span", text: "Annual membership payment required to book"
  end

  test "the calendar tells a member who has not paid why they cannot book and how to pay" do
    user = User.create!(email_address: "assoc@example.com", password: "password123", approved: true)
    associate = user.memberships.create!(membership_type: :associate, starts_on: Date.current)
    sign_in_as(user)
    get calendar_path

    assert_select "[data-membership-required]", text: /paid annual membership/
    assert_select "a[href=?]", new_membership_payment_path(associate), text: /Pay your annual membership/
  end

  test "the calendar shows no membership notice to a member who has paid" do
    sign_in_as(@viewer)
    get calendar_path

    assert_select "[data-membership-required]", count: 0
    assert_select "a[href=?]", new_booking_path, text: "Book Space"
  end

  test "editor can confirm booking" do
    pending_booking = bookings(:pending_booking)
    sign_in_as(@editor)
    patch confirm_booking_path(pending_booking)
    assert_redirected_to calendar_path
    pending_booking.reload
    assert pending_booking.confirmed?
  end

  test "confirm records the approving user" do
    pending_booking = bookings(:pending_booking)
    sign_in_as(@editor)
    patch confirm_booking_path(pending_booking)
    pending_booking.reload
    assert_equal @editor, pending_booking.approved_by
  end

  test "confirm records the approval time" do
    pending_booking = bookings(:pending_booking)
    sign_in_as(@editor)
    freeze_time do
      patch confirm_booking_path(pending_booking)
      pending_booking.reload
      assert_equal Time.current, pending_booking.approved_at
    end
  end

  test "viewer cannot confirm bookings" do
    pending_booking = bookings(:pending_booking)
    sign_in_as(@viewer)
    patch confirm_booking_path(pending_booking)
    assert_redirected_to root_path
    pending_booking.reload
    assert pending_booking.pending?
  end

  test "booking owner can cancel their booking" do
    pending_booking = bookings(:pending_booking)
    sign_in_as(@viewer)
    patch cancel_booking_path(pending_booking)
    assert_redirected_to calendar_path
    pending_booking.reload
    assert pending_booking.cancelled?
  end

  # Decision emails
  test "confirming a pending booking emails the booker when the flag is on" do
    Flipper.enable(:f234_booking_decision_email)
    sign_in_as(@editor)
    booking = bookings(:pending_booking)
    assert_enqueued_email_with BookingMailer, :confirmed, args: [ booking ] do
      patch confirm_booking_path(booking)
    end
  end

  test "declining a pending booking emails the booker when the flag is on" do
    Flipper.enable(:f234_booking_decision_email)
    sign_in_as(@editor)
    booking = bookings(:pending_booking)
    assert_enqueued_email_with BookingMailer, :declined, args: [ booking ] do
      patch cancel_booking_path(booking)
    end
  end

  test "confirming or declining emails nobody when the flag is off" do
    sign_in_as(@editor)
    booking = bookings(:pending_booking)
    assert_no_enqueued_emails do
      patch confirm_booking_path(booking)
      booking.reload.pending!
      patch cancel_booking_path(booking)
    end
  end

  test "the flag is checked for the booker, not the editor" do
    sign_in_as(@editor)
    booking = bookings(:pending_booking)

    Flipper.enable_actor(:f234_booking_decision_email, @editor)
    assert_no_enqueued_emails { patch confirm_booking_path(booking) }

    booking.reload.pending!
    Flipper.enable_actor(:f234_booking_decision_email, @viewer)
    assert_enqueued_emails(1) { patch confirm_booking_path(booking) }
  end

  test "a booker who cancels their own pending booking is not emailed" do
    Flipper.enable(:f234_booking_decision_email)
    sign_in_as(@viewer)
    assert_no_enqueued_emails { patch cancel_booking_path(bookings(:pending_booking)) }
  end

  test "cancelling a confirmed booking, or repeating a decision, emails nobody" do
    Flipper.enable(:f234_booking_decision_email)
    sign_in_as(@editor)
    booking = bookings(:pending_booking)
    booking.confirmed!
    assert_no_enqueued_emails do
      patch confirm_booking_path(booking)
      patch cancel_booking_path(booking)
      patch cancel_booking_path(booking)
    end
  end

  test "calendar hides edit and cancel buttons from non-admin users" do
    # Create a confirmed booking owned by the viewer — they should NOT see Edit/Cancel
    viewer_booking = Booking.create!(
      space: @space, user: @viewer, title: "Viewer Booking",
      starts_at: 3.days.from_now, ends_at: 3.days.from_now + 2.hours,
      status: :confirmed, agree_booking_rules: "1", agree_ethics: "1"
    )
    sign_in_as(@viewer)
    get calendar_path
    assert_response :success
    assert_not_includes response.body, edit_booking_path(viewer_booking)
    assert_not_includes response.body, cancel_booking_path(viewer_booking)
  end

  test "calendar shows edit and cancel buttons to admin users" do
    sign_in_as(@editor)
    get calendar_path(month: @booking.starts_at.strftime("%Y-%m"))
    assert_response :success
    assert_includes response.body, edit_booking_path(@booking)
    assert_includes response.body, cancel_booking_path(@booking)
  end

  # Payment tracking tests

  test "editor can mark booking as paid" do
    sign_in_as(@editor)
    unpaid_booking = Booking.create!(
      space: @space, user: @viewer, title: "Unpaid Booking",
      starts_at: 1.week.from_now, ends_at: 1.week.from_now + 1.hour,
      status: :confirmed, paid: false,
      agree_booking_rules: "1", agree_ethics: "1"
    )

    patch mark_as_paid_booking_path(unpaid_booking)
    assert_redirected_to calendar_path
    assert_equal "Booking marked as paid", flash[:notice]

    unpaid_booking.reload
    assert unpaid_booking.paid
  end

  test "viewer cannot mark booking as paid" do
    sign_in_as(@viewer)
    other_user = User.create!(email_address: "other@test.com", password: "password", approved: true)
    unpaid_booking = Booking.create!(
      space: @space, user: other_user, title: "Unpaid Booking",
      starts_at: 1.week.from_now, ends_at: 1.week.from_now + 1.hour,
      status: :confirmed, paid: false,
      agree_booking_rules: "1", agree_ethics: "1"
    )

    patch mark_as_paid_booking_path(unpaid_booking)
    assert_redirected_to root_path
    assert_equal "You don't have permission to do that.", flash[:alert]

    unpaid_booking.reload
    assert_not unpaid_booking.paid
  end

  # Range display tests

  test "calendar shows multi-day booking on its start date" do
    multi_day = Booking.create!(
      space: @space, user: @owner, title: "Multi Day Event",
      starts_at: Date.current.beginning_of_month + 5.days,
      ends_at: Date.current.beginning_of_month + 8.days,
      status: :confirmed, agree_booking_rules: "1", agree_ethics: "1"
    )
    get calendar_path(month: Date.current.strftime("%Y-%m"))
    assert_response :success
    assert_includes response.body, multi_day.title
  end

  test "calendar shows multi-day booking on intermediate days" do
    start_date = Date.current.beginning_of_month + 5.days
    multi_day = Booking.create!(
      space: @space, user: @owner, title: "Multi Day Intermediate",
      starts_at: start_date,
      ends_at: start_date + 3.days,
      status: :confirmed, agree_booking_rules: "1", agree_ethics: "1"
    )
    get calendar_path(month: Date.current.strftime("%Y-%m"))
    assert_response :success
    # The title should appear at least twice (start day + intermediate days)
    assert response.body.scan(multi_day.title).length >= 2
  end

  test "calendar fetches booking that starts before month but ends within it" do
    multi_day = Booking.create!(
      space: @space, user: @owner, title: "Spans Month Boundary",
      starts_at: Date.current.beginning_of_month - 2.days,
      ends_at: Date.current.beginning_of_month + 1.day,
      status: :confirmed, agree_booking_rules: "1", agree_ethics: "1"
    )
    get calendar_path(month: Date.current.strftime("%Y-%m"))
    assert_response :success
    assert_includes response.body, multi_day.title
  end

  test "marking as paid persists the status" do
    sign_in_as(@editor)
    unpaid_booking = Booking.create!(
      space: @space, user: @viewer, title: "Unpaid Booking",
      starts_at: 1.week.from_now, ends_at: 1.week.from_now + 1.hour,
      status: :confirmed, paid: false,
      agree_booking_rules: "1", agree_ethics: "1"
    )

    patch mark_as_paid_booking_path(unpaid_booking)
    unpaid_booking.reload
    assert_equal true, unpaid_booking.paid
  end

  private

  def unpaid_past_booking(user)
    Booking.create!(
      space: @space, user: user, title: "Fringe gig",
      starts_at: 3.weeks.ago, ends_at: 3.weeks.ago + 2.hours,
      status: :confirmed, paid: false,
      agree_booking_rules: "1", agree_ethics: "1"
    )
  end

  def phone_list_month
    Date.current.next_month.beginning_of_month
  end

  test "with f235 on, the calendar lists the month's bookings by day with time, space and status" do
    Flipper.enable(:f235_calendar_phone_list)
    starts_at = (phone_list_month + 9.days).in_time_zone.change(hour: 14)
    Booking.create!(space: spaces(:back_room), user: @viewer, title: "Life drawing",
                    starts_at: starts_at, ends_at: starts_at + 2.hours,
                    agree_booking_rules: "1", agree_ethics: "1")

    get calendar_path(month: phone_list_month.strftime("%Y-%m"))

    assert_select "[data-calendar-list].md\\:hidden" do
      assert_select "h3", text: starts_at.strftime("%A %-d %B")
      assert_select "li", text: /14:00–16:00/
      assert_select "li", text: /Life drawing/
      assert_select "li", text: /Back Room/
      assert_select "li", text: /Pending/
    end
    assert_select "[data-calendar-grid].hidden.md\\:block"
  end

  test "with f235 on, a booking spanning days is listed on each day with its start and end" do
    Flipper.enable(:f235_calendar_phone_list)
    starts_at = (phone_list_month + 3.days).in_time_zone.change(hour: 10)
    Booking.create!(space: @space, user: @owner, title: "Residency", status: :confirmed,
                    starts_at: starts_at, ends_at: starts_at + 2.days,
                    agree_booking_rules: "1", agree_ethics: "1")

    get calendar_path(month: phone_list_month.strftime("%Y-%m"))

    assert_select "[data-calendar-list] li", text: /Residency/, count: 3
    assert_select "[data-calendar-list] li", text: /#{starts_at.strftime("%a %-d %b, %H:%M")}–#{(starts_at + 2.days).strftime("%a %-d %b, %H:%M")}/, count: 3
    assert_select "[data-calendar-list] li", text: /Confirmed\s+Residency/, count: 3
  end

  test "with f235 on, today's bookings are marked as today" do
    Flipper.enable(:f235_calendar_phone_list)
    Booking.create!(space: @space, user: @owner, title: "Today's session", status: :confirmed,
                    starts_at: Date.current.in_time_zone.change(hour: 1), ends_at: Date.current.in_time_zone.change(hour: 2),
                    agree_booking_rules: "1", agree_ethics: "1")

    get calendar_path(month: Date.current.strftime("%Y-%m"))

    assert_select "[data-calendar-list] h3[aria-current='date']", text: /Today/
  end

  test "with f235 on, a month with no bookings says so" do
    Flipper.enable(:f235_calendar_phone_list)

    get calendar_path(month: (Date.current + 2.years).strftime("%Y-%m"))

    assert_select "[data-calendar-list]", text: /No bookings this month/
  end

  test "with f235 on for owners, an owner sees the list and a signed-out visitor sees only the grid" do
    Flipper.enable_group(:f235_calendar_phone_list, :owners)

    get calendar_path(month: phone_list_month.strftime("%Y-%m"))
    assert_select "[data-calendar-list]", count: 0
    assert_select "[data-calendar-grid].hidden", count: 0

    sign_in_as(@owner)
    get calendar_path(month: phone_list_month.strftime("%Y-%m"))
    assert_select "[data-calendar-list]"
  end

  test "with f235 off, the calendar has only the month grid" do
    get calendar_path(month: phone_list_month.strftime("%Y-%m"))

    assert_select "[data-calendar-list]", count: 0
    assert_select "[data-calendar-grid]"
    assert_select "[data-calendar-grid].hidden", count: 0
  end
end
