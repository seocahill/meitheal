# Preview at http://localhost:3000/rails/mailers/booking_mailer
class BookingMailerPreview < ActionMailer::Preview
  def confirmed_unpaid
    BookingMailer.confirmed(Booking.last.tap { |booking| booking.paid = false })
  end

  def confirmed_paid
    BookingMailer.confirmed(Booking.last.tap { |booking| booking.paid = true })
  end

  def declined
    BookingMailer.declined(Booking.last)
  end

  def date_change_approved
    BookingMailer.date_change_approved(Booking.last)
  end

  def date_change_declined
    booking = Booking.last
    BookingMailer.date_change_declined(booking, booking.starts_at + 1.week, booking.ends_at + 1.week)
  end
end
