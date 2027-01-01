module BookingsHelper
  # A booking's times, giving the end day only when it differs: "Sat 9 Jan, 19:00–21:00".
  def booking_times(starts_at, ends_at)
    same_day = starts_at.to_date == ends_at.to_date
    "#{starts_at.strftime("%a %-d %b, %H:%M")}–#{ends_at.strftime(same_day ? "%H:%M" : "%a %-d %b, %H:%M")}"
  end

  # Follows the booker's flag, not the viewer's, so an editor's approval honours what the booker chose.
  def moves_listings?(booking)
    Flipper.enabled?(:f299_move_event_listing, booking.user)
  end

  def listing_time(listing)
    listing.starts_at.strftime("%a %-d %b, %H:%M")
  end

  def left_behind_listing_message(listing)
    "The listing “#{listing.title}” still shows #{listing_time(listing)}. #{kept_listing_reason(listing)}".strip
  end

  # Why a listing's date can't move with a booking, or nil if it can.
  def kept_listing_reason(listing)
    if listing.ticket_orders? then "It has ticket orders."
    elsif listing.ticket_url.present? then "It sells tickets on another site."
    end
  end
end
