class HomeController < ApplicationController
  allow_unauthenticated_access
  layout "homepage"

  def index
    if authenticated?
      redirect_to dashboard_path
    else
      @upcoming_events = Event.published.upcoming.limit(3)
      @show_upcoming_events_on_phones = Flipper.enabled?(:f270_home_events_on_phones, Current.user)
    end
  end
end
