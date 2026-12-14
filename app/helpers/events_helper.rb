module EventsHelper
  # A map search link rather than an embedded map, so no third-party service loads on our pages.
  def venue_map_url(address)
    "https://www.openstreetmap.org/search?query=#{ERB::Util.url_encode(address.squish)}"
  end
end
