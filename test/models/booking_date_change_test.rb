require "test_helper"

class BookingDateChangeTest < ActiveSupport::TestCase
  setup do
    @starts_at = 1.week.from_now.change(hour: 19)
    @new_start = 3.weeks.from_now.change(hour: 14)
    @booking = book(users(:viewer), @starts_at, status: :confirmed, paid: true)
  end

  test "a confirmed booking moves straight to a free date, keeping its length, confirmation and payment" do
    assert @booking.request_date_change(@new_start)

    @booking.reload
    assert_equal @new_start, @booking.starts_at
    assert_equal @new_start + 2.hours, @booking.ends_at
    assert @booking.confirmed?
    assert @booking.paid?
    assert_not @booking.date_change_requested?
  end

  test "a booking can move to a time that overlaps its own current time" do
    assert @booking.request_date_change(@starts_at + 1.hour)
    assert_equal @starts_at + 1.hour, @booking.reload.starts_at
  end

  test "a clash with a confirmed or pending booking in the same space keeps the date and records the request" do
    %i[confirmed pending].each do |status|
      other = book(users(:owner), @new_start + 1.hour, status: status)

      assert @booking.request_date_change(@new_start)

      @booking.reload
      assert_equal @starts_at, @booking.starts_at
      assert @booking.date_change_requested?
      assert_equal @new_start, @booking.requested_starts_at
      assert_equal @new_start + 2.hours, @booking.requested_ends_at
      assert_equal [ other ], @booking.requested_date_clashes.to_a
      other.destroy!
    end
  end

  test "a clash in a linked space records the request" do
    book(users(:owner), @new_start, space: spaces(:whole_building))
    assert @booking.request_date_change(@new_start)
    assert_equal @starts_at, @booking.reload.starts_at
    assert @booking.date_change_requested?
  end

  test "cancelled, back-to-back and unlinked space bookings do not clash" do
    book(users(:owner), @new_start, status: :cancelled)
    book(users(:owner), @new_start - 2.hours)
    book(users(:owner), @new_start + 2.hours)
    book(users(:owner), @new_start, space: spaces(:back_room))

    assert @booking.request_date_change(@new_start)
    assert_equal @new_start, @booking.reload.starts_at
  end

  test "a blank, unreadable or past date is refused and changes nothing" do
    { nil => "can't be blank", "nonsense" => "can't be blank", 1.day.ago => "must be in the future" }.each do |value, message|
      assert_not @booking.request_date_change(value)
      assert_equal [ message ], @booking.errors[:requested_starts_at]
      assert_equal @starts_at, @booking.reload.starts_at
      assert_nil @booking.requested_starts_at
    end
  end

  test "accepting a request moves the booking and records who approved it" do
    book(users(:owner), @new_start)
    @booking.request_date_change(@new_start)

    freeze_time do
      assert @booking.accept_date_change(users(:editor))
      @booking.reload
      assert_equal @new_start, @booking.starts_at
      assert_equal @new_start + 2.hours, @booking.ends_at
      assert_nil @booking.requested_starts_at
      assert_equal users(:editor), @booking.approved_by
      assert_equal Time.current, @booking.approved_at
    end
  end

  test "accepting is refused while a linked space is booked then" do
    book(users(:owner), @new_start, space: spaces(:whole_building))
    @booking.request_date_change(@new_start)

    assert_not @booking.accept_date_change(users(:editor))
    assert_includes @booking.errors[:base], "conflicts with an existing booking on a linked space"
    assert_equal @starts_at, @booking.reload.starts_at
    assert @booking.date_change_requested?
  end

  test "changing the booking's dates by any route settles an outstanding request" do
    book(users(:owner), @new_start)
    @booking.request_date_change(@new_start)
    @booking.update!(starts_at: @starts_at - 1.hour)
    assert_nil @booking.reload.requested_starts_at
  end

  test "with_date_change_request lists confirmed bookings with a request still ahead, soonest first" do
    later = book(users(:viewer), @starts_at, status: :confirmed, requested_starts_at: @new_start + 1.day)
    @booking.update!(requested_starts_at: @new_start)
    book(users(:viewer), @starts_at, status: :cancelled, requested_starts_at: @new_start)
    book(users(:viewer), @starts_at, status: :confirmed, requested_starts_at: 1.day.ago)

    assert_equal [ @booking, later ], Booking.with_date_change_request.to_a
  end

  test "only confirmed bookings still to come can change date this way, by the booker or an editor" do
    assert @booking.date_changeable_by?(users(:viewer))
    assert @booking.date_changeable_by?(users(:editor))
    assert_not @booking.date_changeable_by?(User.new)
    assert_not @booking.date_changeable_by?(nil)

    @booking.status = :pending
    assert_not @booking.date_changeable_by?(users(:viewer))
    @booking.status = :confirmed
    @booking.starts_at = 1.hour.ago
    assert_not @booking.date_changeable_by?(users(:viewer))
  end

  private

  def book(user, starts_at, space: spaces(:front_room), **attrs)
    Booking.create!(space: space, user: user, title: "Gig", starts_at: starts_at, ends_at: starts_at + 2.hours,
                    agree_booking_rules: "1", agree_ethics: "1", **attrs)
  end
end
