require "test_helper"

class BookingMailerTest < ActionMailer::TestCase
  setup do
    @booking = bookings(:pending_booking)
    @booking.update!(starts_at: Time.zone.local(2030, 1, 12, 19), ends_at: Time.zone.local(2030, 1, 12, 21))
  end

  test "every email goes to the booker, greets them and names the booking and space, in HTML and text" do
    emails = [
      BookingMailer.confirmed(@booking),
      BookingMailer.declined(@booking),
      BookingMailer.date_change_approved(@booking),
      BookingMailer.date_change_declined(@booking, @booking.starts_at + 1.week, @booking.ends_at + 1.week)
    ]

    emails.each do |email|
      assert_equal [ "viewer@example.com" ], email.to
      assert_includes email.subject, "Practice Session"
      each_part(email) do |body|
        assert_includes body, "Hi #{@booking.user.name},"
        assert_includes body, "Practice Session"
        assert_includes body, "Back Room"
        assert_includes body, "Sat 12 Jan, 19:00–21:00"
      end
    end
  end

  test "confirmed says payment is due, with a link to the dashboard, while the booking is unpaid" do
    email = BookingMailer.confirmed(@booking)
    assert_equal "Your booking is confirmed: Practice Session", email.subject
    each_part(email) do |body|
      assert_includes body, "Payment is still due"
      assert_includes body, "http://example.com/dashboard"
    end
  end

  test "confirmed does not mention payment once the booking is paid" do
    @booking.update!(paid: true)
    each_part(BookingMailer.confirmed(@booking)) do |body|
      assert_not_includes body, "Payment"
      assert_includes body, "http://example.com/dashboard"
    end
  end

  test "declined links to the calendar and the contact page" do
    email = BookingMailer.declined(@booking)
    assert_equal "Your booking request was declined: Practice Session", email.subject
    each_part(email) do |body|
      assert_includes body, "http://example.com/calendar"
      assert_includes body, "http://example.com/contact"
    end
  end

  test "date change approved gives the booking's new date" do
    email = BookingMailer.date_change_approved(@booking)
    assert_equal "Your booking has a new date: Practice Session", email.subject
    each_part(email) { |body| assert_includes body, "your booking has moved" }
  end

  test "date change declined gives the date asked for and the date the booking keeps" do
    email = BookingMailer.date_change_declined(@booking, @booking.starts_at + 1.week, @booking.ends_at + 1.week)
    assert_equal "Your date change was declined: Practice Session", email.subject
    each_part(email) do |body|
      assert_includes body, "Sat 19 Jan, 19:00–21:00"
      assert_includes body, "keeps its current date"
      assert_includes body, "http://example.com/contact"
    end
  end

  private

  def each_part(email)
    [ email.html_part, email.text_part ].each { |part| yield part.decoded.force_encoding("UTF-8") }
  end
end
