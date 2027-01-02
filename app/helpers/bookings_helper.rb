module BookingsHelper
  # A booking's times, giving the end day only when it differs: "Sat 9 Jan, 19:00–21:00".
  def booking_times(starts_at, ends_at)
    same_day = starts_at.to_date == ends_at.to_date
    "#{starts_at.strftime("%a %-d %b, %H:%M")}–#{ends_at.strftime(same_day ? "%H:%M" : "%a %-d %b, %H:%M")}"
  end
end
