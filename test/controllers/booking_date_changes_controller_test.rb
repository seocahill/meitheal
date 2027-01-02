require "test_helper"

class BookingDateChangesControllerTest < ActionDispatch::IntegrationTest
  setup do
    Flipper.enable(:f298_change_booking_date)
    @viewer = users(:viewer)
    @editor = users(:editor)
    @starts_at = 1.week.from_now.change(hour: 19)
    @new_start = 3.weeks.from_now.change(hour: 14)
    @booking = book(@viewer, "Opening night", @starts_at, status: :confirmed)
  end

  test "requires signing in" do
    get new_booking_date_change_path(@booking)
    assert_redirected_to new_session_path
  end

  test "the form offers the booking's current start" do
    sign_in_as(@viewer)
    get new_booking_date_change_path(@booking)
    assert_response :success
    assert_select "input[name='booking[requested_starts_at]'][value^='#{@starts_at.strftime("%Y-%m-%dT%H:%M")}']"
  end

  test "the booker moves a confirmed booking to a free date without an editor" do
    sign_in_as(@viewer)
    ask_for(@new_start)

    assert_redirected_to calendar_path(month: @new_start.strftime("%Y-%m"))
    assert_match "Booking moved to", flash[:notice]
    assert_equal @new_start, @booking.reload.starts_at
    assert @booking.confirmed?
  end

  test "a taken date is sent to an editor and the booking keeps its date" do
    book(@editor, "Life drawing", @new_start)
    sign_in_as(@viewer)
    ask_for(@new_start)

    assert_redirected_to calendar_path(month: @starts_at.strftime("%Y-%m"))
    assert_match "An editor will decide", flash[:notice]
    assert_equal @starts_at, @booking.reload.starts_at
    assert @booking.date_change_requested?
  end

  test "a past date shows the form again with the reason" do
    sign_in_as(@viewer)
    ask_for(1.day.ago)
    assert_response :unprocessable_entity
    assert_select ".form-error", text: /New start time must be in the future/
  end

  test "someone else's booking cannot be moved" do
    other = book(@editor, "Not yours", @new_start + 1.day, status: :confirmed)
    sign_in_as(@viewer)
    get new_booking_date_change_path(other)
    assert_redirected_to root_path
    post booking_date_change_path(other), params: { booking: { requested_starts_at: @new_start } }
    assert_redirected_to root_path
    assert_equal @new_start + 1.day, other.reload.starts_at
  end

  test "a pending booking cannot be moved this way" do
    sign_in_as(@viewer)
    get new_booking_date_change_path(bookings(:pending_booking))
    assert_redirected_to root_path
  end

  test "with the flag off, the booker cannot use the page" do
    Flipper.disable(:f298_change_booking_date)
    sign_in_as(@viewer)
    get new_booking_date_change_path(@booking)
    assert_redirected_to root_path
    ask_for(@new_start)
    assert_redirected_to root_path
    assert_equal @starts_at, @booking.reload.starts_at
  end

  test "an editor approves a request" do
    book(@editor, "Life drawing", @new_start)
    @booking.request_date_change(@new_start)
    sign_in_as(@editor)
    patch booking_date_change_path(@booking)

    assert_redirected_to calendar_path(month: @new_start.strftime("%Y-%m"))
    assert_equal @new_start, @booking.reload.starts_at
    assert_equal @editor, @booking.approved_by
  end

  test "an editor is told when a linked space blocks the move" do
    book(@editor, "Festival", @new_start, space: spaces(:whole_building))
    @booking.request_date_change(@new_start)
    sign_in_as(@editor)
    patch booking_date_change_path(@booking)

    assert_match "conflicts with an existing booking on a linked space", flash[:alert]
    assert_equal @starts_at, @booking.reload.starts_at
  end

  test "approving when there is no request changes nothing" do
    sign_in_as(@editor)
    patch booking_date_change_path(@booking)
    assert_equal "There is no date change to approve.", flash[:alert]
    assert_equal @starts_at, @booking.reload.starts_at
  end

  test "the booker cannot approve their own request" do
    book(@editor, "Life drawing", @new_start)
    @booking.request_date_change(@new_start)
    sign_in_as(@viewer)
    patch booking_date_change_path(@booking)
    assert_redirected_to root_path
    assert_equal @starts_at, @booking.reload.starts_at
  end

  test "an editor declines, or the booker withdraws, a request and the booking keeps its date" do
    book(@editor, "Life drawing", @new_start)
    [ @editor, @viewer ].each do |user|
      @booking.request_date_change(@new_start)
      sign_in_as(user)
      delete booking_date_change_path(@booking)
      assert_redirected_to calendar_path(month: @starts_at.strftime("%Y-%m"))
      assert_nil @booking.reload.requested_starts_at
      assert_equal @starts_at, @booking.starts_at
      assert @booking.confirmed?
    end
  end

  test "another member cannot withdraw a request" do
    other = book(@editor, "Not yours", @starts_at + 1.day, status: :confirmed, requested_starts_at: @new_start)
    sign_in_as(@viewer)
    delete booking_date_change_path(other)
    assert_redirected_to root_path
    assert other.reload.date_change_requested?
  end

  test "editors see requests and what they clash with on the calendar and dashboard" do
    book(users(:owner), "Life drawing", @new_start)
    @booking.request_date_change(@new_start)

    sign_in_as(@editor)
    [ calendar_path, dashboard_path ].each do |path|
      get path
      assert_select "[data-date-change-request='#{@booking.id}']" do
        assert_select "*", text: /Opening night/
        assert_select "*", text: /Clashes with Life drawing/
        assert_select "form[action='#{booking_date_change_path(@booking)}'] button", text: "Approve"
        assert_select "form[action='#{booking_date_change_path(@booking)}'] button", text: "Decline"
      end
    end

    sign_in_as(@viewer)
    [ calendar_path, dashboard_path ].each do |path|
      get path
      assert_select "[data-date-change-request]", count: 0
    end
  end

  test "the booker's edit form for a confirmed booking leads to the date change page, so a clash can't skip the editor" do
    sign_in_as(@viewer)
    get edit_booking_path(@booking)
    assert_redirected_to new_booking_date_change_path(@booking)

    patch booking_path(@booking), params: { booking: { starts_at: @new_start, ends_at: @new_start + 2.hours } }
    assert_redirected_to new_booking_date_change_path(@booking)
    assert_equal @starts_at, @booking.reload.starts_at
  end

  test "editors and pending bookings still use the edit form" do
    sign_in_as(@viewer)
    get edit_booking_path(bookings(:pending_booking))
    assert_response :success

    sign_in_as(@editor)
    get edit_booking_path(@booking)
    assert_response :success
  end

  test "with the flag off, the booker's edit form is unchanged" do
    Flipper.disable(:f298_change_booking_date)
    sign_in_as(@viewer)
    get edit_booking_path(@booking)
    assert_response :success
  end

  test "the dashboard offers a date change, then shows the request and lets the booker withdraw it" do
    Flipper.enable(:f233_member_bookings)
    sign_in_as(@viewer)
    get dashboard_path
    assert_select "[data-member-booking='#{@booking.id}'] a[href='#{new_booking_date_change_path(@booking)}']", text: "Change date"

    book(@editor, "Life drawing", @new_start)
    @booking.request_date_change(@new_start)
    get dashboard_path
    assert_select "[data-member-booking='#{@booking.id}']" do
      assert_select "p", text: /Asked to move to #{@new_start.strftime("%a %-d %b, %H:%M")}/
      assert_select "form[action='#{booking_date_change_path(@booking)}'] button", text: "Withdraw request"
    end
  end

  test "approving a date change emails the booker when the flag is on" do
    Flipper.enable(:f234_booking_decision_email)
    request_taken_date
    sign_in_as(@editor)
    assert_enqueued_email_with BookingMailer, :date_change_approved, args: [ @booking ] do
      patch booking_date_change_path(@booking)
    end
  end

  test "declining a date change emails the booker the date they asked for when the flag is on" do
    Flipper.enable(:f234_booking_decision_email)
    request_taken_date
    sign_in_as(@editor)
    assert_enqueued_email_with BookingMailer, :date_change_declined, args: [ @booking, @new_start, @new_start + 2.hours ] do
      delete booking_date_change_path(@booking)
    end
  end

  test "deciding a date change emails nobody when the flag is off" do
    sign_in_as(@editor)
    request_taken_date
    assert_no_enqueued_emails { delete booking_date_change_path(@booking) }
    request_taken_date
    assert_no_enqueued_emails { patch booking_date_change_path(@booking) }
  end

  test "a booker who withdraws their request, or moves to a free date, is not emailed" do
    Flipper.enable(:f234_booking_decision_email)
    request_taken_date
    sign_in_as(@viewer)
    assert_no_enqueued_emails do
      delete booking_date_change_path(@booking)
      ask_for(@new_start + 1.week)
    end
  end

  test "a date change that is blocked, or already decided, emails nobody" do
    Flipper.enable(:f234_booking_decision_email)
    book(@editor, "Festival", @new_start, space: spaces(:whole_building))
    @booking.request_date_change(@new_start)
    sign_in_as(@editor)
    assert_no_enqueued_emails do
      patch booking_date_change_path(@booking)
      @booking.reload.update!(requested_starts_at: nil)
      patch booking_date_change_path(@booking)
      delete booking_date_change_path(@booking)
    end
  end

  private

  def request_taken_date
    book(@editor, "Life drawing", @new_start)
    @booking.reload.request_date_change(@new_start)
  end

  def ask_for(starts_at)
    post booking_date_change_path(@booking), params: { booking: { requested_starts_at: starts_at } }
  end

  def book(user, title, starts_at, space: spaces(:front_room), **attrs)
    Booking.create!(space: space, user: user, title: title, starts_at: starts_at, ends_at: starts_at + 2.hours,
                    agree_booking_rules: "1", agree_ethics: "1", **attrs)
  end
end
