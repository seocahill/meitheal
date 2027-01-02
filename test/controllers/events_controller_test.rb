require "test_helper"

class EventsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:owner)
    @editor = users(:editor)
    @viewer = users(:viewer)
    @draft_event = events(:draft_event)
    @published_event = events(:published_event)
  end

  # Public access tests
  test "index shows only published events to public" do
    get events_path
    assert_response :success
    assert_includes response.body, @published_event.title
    assert_not_includes response.body, @draft_event.title
  end

  test "show leaves out the venue with the flag off" do
    @published_event.update!(venue_name: "The Back Room", venue_address: "1 Main Street, Ballina")

    get event_path(@published_event)

    assert_not_includes response.body, "The Back Room"
    assert_select "a[href^='https://www.openstreetmap.org']", count: 0
  end

  test "show gives the venue name and a map link for its address with the flag on" do
    Flipper.enable(:f271_event_venue)
    @published_event.update!(venue_name: "The Back Room", venue_address: "1 Main Street, Ballina")

    get event_path(@published_event)

    assert_select "#event-venue" do
      assert_select "span", text: "The Back Room"
      assert_select "a[href=?]", "https://www.openstreetmap.org/search?query=1%20Main%20Street%2C%20Ballina", text: "1 Main Street, Ballina"
    end
  end

  test "show gives just the venue name when there is no address with the flag on" do
    Flipper.enable(:f271_event_venue)
    @published_event.update!(venue_name: "The Back Room")

    get event_path(@published_event)

    assert_select "#event-venue span", text: "The Back Room"
    assert_select "#event-venue a", count: 0
  end

  test "show gives just the map link when there is no venue name with the flag on" do
    Flipper.enable(:f271_event_venue)
    @published_event.update!(venue_address: "1 Main Street\nBallina")

    get event_path(@published_event)

    assert_select "#event-venue a[href=?]", "https://www.openstreetmap.org/search?query=1%20Main%20Street%20Ballina"
  end

  test "show gives owners the venue when the flag is on for owners" do
    Flipper.enable_group(:f271_event_venue, :owners)
    @published_event.update!(venue_name: "The Back Room")
    sign_in_as(@owner)

    get event_path(@published_event)

    assert_select "#event-venue span", text: "The Back Room"
  end

  test "show leaves the venue out for visitors when the flag is on only for owners" do
    Flipper.enable_group(:f271_event_venue, :owners)
    @published_event.update!(venue_name: "The Back Room")

    get event_path(@published_event)

    assert_select "#event-venue", count: 0
  end

  test "show has no venue section when none is set with the flag on" do
    Flipper.enable(:f271_event_venue)

    get event_path(@published_event)

    assert_select "#event-venue", count: 0
  end

  test "index lists events furthest in the future first with the flag off" do
    past = Event.create!(title: "Last Month Talk", starts_at: 1.month.ago, published: true, user: @editor)
    soon = Event.create!(title: "Tomorrow Gig", starts_at: 1.day.from_now, published: true, user: @editor)

    get events_path

    assert_response :success
    titles = css_select("article h2 a").map(&:text)
    assert titles.index(@published_event.title) < titles.index(soon.title)
    assert titles.index(soon.title) < titles.index(past.title)
    assert_select "h2", text: "Past events", count: 0
  end

  test "index lists upcoming events soonest first, then past events newest first, with the flag on" do
    Flipper.enable(:f269_events_upcoming_first)
    older = Event.create!(title: "Last Year Show", starts_at: 1.year.ago, published: true, user: @editor)
    recent = Event.create!(title: "Last Month Talk", starts_at: 1.month.ago, published: true, user: @editor)
    soon = Event.create!(title: "Tomorrow Gig", starts_at: 1.day.from_now, published: true, user: @editor)

    get events_path

    assert_response :success
    assert_select "section#upcoming-events article h3 a" do |links|
      titles = links.map(&:text)
      assert_equal soon.title, titles.first
      assert titles.index(soon.title) < titles.index(@published_event.title)
      assert_not_includes titles, recent.title
    end
    assert_select "section#past-events h2", "Past events"
    assert_select "section#past-events article h3 a" do |links|
      assert_equal [ recent.title, older.title ], links.map(&:text)
    end
  end

  test "index shows each event's day, date, start time and venue with the flag on" do
    Flipper.enable(:f269_events_upcoming_first)
    starts_at = 3.days.from_now.change(hour: 19, min: 30)
    Event.create!(title: "Venue Gig", starts_at: starts_at, venue_name: "The Back Room", published: true, user: @editor)

    get events_path

    assert_select "article", text: /Venue Gig/ do
      assert_select "p", text: "#{starts_at.strftime('%A %d %B %Y')}, 7:30pm · The Back Room"
    end
  end

  test "index leaves out the venue when an event has none with the flag on" do
    Flipper.enable(:f269_events_upcoming_first)
    starts_at = 3.days.from_now.change(hour: 20, min: 0)
    Event.create!(title: "No Venue Gig", starts_at: starts_at, published: true, user: @editor)

    get events_path

    assert_select "article", text: /No Venue Gig/ do
      assert_select "p", text: "#{starts_at.strftime('%A %d %B %Y')}, 8:00pm"
    end
  end

  test "index hides drafts from the public with the flag on" do
    Flipper.enable(:f269_events_upcoming_first)

    get events_path

    assert_includes response.body, @published_event.title
    assert_not_includes response.body, @draft_event.title
  end

  test "index shows editors every draft with the flag on" do
    Flipper.enable(:f269_events_upcoming_first)
    sign_in_as(@editor)

    get events_path

    assert_select "section#upcoming-events", text: /#{@draft_event.title}/
  end

  test "index shows a member their own drafts with the flag on" do
    Flipper.enable(:f269_events_upcoming_first)
    sign_in_as(@viewer)

    get events_path

    assert_select "section#upcoming-events", text: /#{@draft_event.title}/
  end

  test "index pages upcoming events ten at a time with the flag on" do
    Flipper.enable(:f269_events_upcoming_first)
    11.times { |i| Event.create!(title: "Series Night #{i + 1}", starts_at: (i + 1).hours.from_now, published: true, user: @editor) }

    get events_path

    assert_select "section#upcoming-events article", 10
    assert_select "section#upcoming-events nav a[href*='upcoming_page=2']"

    get events_path(upcoming_page: 2)

    assert_select "section#upcoming-events article", 3
  end

  test "index leaves out the upcoming page links when everything fits on one page with the flag on" do
    Flipper.enable(:f269_events_upcoming_first)

    get events_path

    assert_select "section#upcoming-events nav", count: 0
  end

  test "index pages past events five at a time with the flag on" do
    Flipper.enable(:f269_events_upcoming_first)
    6.times { |i| Event.create!(title: "Archive Night #{i + 1}", starts_at: (i + 1).days.ago, published: true, user: @editor) }

    get events_path

    assert_select "section#past-events article", 5
    assert_select "section#past-events nav a[href*='page=2'][href$='#past-events']"

    get events_path(page: 2)

    assert_select "section#past-events article", 1
    assert_select "section#past-events article h3 a", "Archive Night 6"
  end

  test "index keeps each section's page when paging the other with the flag on" do
    Flipper.enable(:f269_events_upcoming_first)
    11.times { |i| Event.create!(title: "Series Night #{i + 1}", starts_at: (i + 1).hours.from_now, published: true, user: @editor) }
    6.times { |i| Event.create!(title: "Archive Night #{i + 1}", starts_at: (i + 1).days.ago, published: true, user: @editor) }

    get events_path(upcoming_page: 2)

    assert_select "section#past-events nav a[href*='upcoming_page=2'][href*='page=2']"
  end

  test "index says nothing is coming up when there are no upcoming events with the flag on" do
    Flipper.enable(:f269_events_upcoming_first)
    Event.where("starts_at > ?", Time.current).destroy_all

    get events_path

    assert_select "section#upcoming-events p", "Nothing coming up yet."
  end

  test "index does not claim nothing is coming up on a page past the last with the flag on" do
    Flipper.enable(:f269_events_upcoming_first)

    get events_path(upcoming_page: 5)

    assert_select "section#upcoming-events p", text: "Nothing coming up yet.", count: 0
  end

  test "index shows the owner the upcoming-first page when the flag is on for owners" do
    Flipper.enable_group(:f269_events_upcoming_first, :owners)
    sign_in_as(@owner)

    get events_path

    assert_select "section#upcoming-events"
  end

  test "index shows visitors the original page when the flag is on only for owners" do
    Flipper.enable_group(:f269_events_upcoming_first, :owners)

    get events_path

    assert_select "section#upcoming-events", count: 0
  end

  test "show displays published event to public" do
    get event_path(@published_event)
    assert_response :success
    assert_includes response.body, @published_event.title
  end

  test "show gives link previews the event title, description and url" do
    get event_path(@published_event)

    assert_select "title", "Published Workshop | THENCF"
    assert_select "meta[property='og:title'][content='Published Workshop']"
    assert_select "meta[property='og:description'][content=?]", "A published event visible to all"
    assert_select "meta[property='og:url'][content=?]", event_url(@published_event)
    assert_select "meta[property='og:type'][content='website']"
    assert_select "meta[property='og:site_name'][content='THENCF']"
    assert_select "meta[name='twitter:card'][content='summary']"
    assert_select "meta[property='og:image']", count: 0
  end

  test "show gives link previews an absolute image url when the event has an image" do
    @published_event.image.attach(fixture_file_upload("sample.png", "image/png"))

    get event_path(@published_event)

    assert_select "meta[property='og:image'][content^='http://www.example.com/rails/active_storage/']"
    assert_select "meta[name='twitter:card'][content='summary_large_image']"
  end

  test "show describes rich text events in plain text for link previews" do
    event = events(:ticketed_event)
    event.update!(rich_description: "<div>Doors at <strong>eight</strong> &amp; music after</div>")

    get event_path(event)

    assert_select "meta[property='og:description'][content=?]", "Doors at eight & music after"
  end

  test "show truncates long descriptions for link previews" do
    @published_event.update!(description: "word " * 200)

    get event_path(@published_event)

    description = css_select("meta[property='og:description']").first["content"]
    assert_operator description.length, :<=, 200
    assert description.end_with?("...")
  end

  test "show redirects for draft event when not signed in" do
    get event_path(@draft_event)
    assert_redirected_to events_path
  end

  # Authenticated user tests
  test "signed in user can view their own draft event" do
    sign_in_as(@viewer)
    get event_path(@draft_event)
    assert_response :success
  end

  test "editor can view any draft event" do
    sign_in_as(@editor)
    get event_path(@draft_event)
    assert_response :success
  end

  # Create tests
  test "new requires authentication" do
    get new_event_path
    assert_redirected_to new_session_path
  end

  test "signed in user can access new event form" do
    sign_in_as(@viewer)
    get new_event_path
    assert_response :success
  end

  test "event form has no venue fields with the flag off" do
    sign_in_as(@viewer)

    get new_event_path

    assert_select "input[name='event[venue_name]']", count: 0
    assert_select "textarea[name='event[venue_address]']", count: 0
  end

  test "event form has venue name and address fields with the flag on" do
    Flipper.enable(:f271_event_venue)
    sign_in_as(@viewer)

    get edit_event_path(@draft_event)

    assert_select "label[for='event_venue_name']", "Venue name"
    assert_select "input[name='event[venue_name]']"
    assert_select "label[for='event_venue_address']", "Venue address"
    assert_select "textarea[name='event[venue_address]']"
  end

  test "event owner can set the venue" do
    sign_in_as(@viewer)

    patch event_path(@draft_event), params: { event: { venue_name: "The Back Room", venue_address: "1 Main Street, Ballina" } }

    @draft_event.reload
    assert_equal "The Back Room", @draft_event.venue_name
    assert_equal "1 Main Street, Ballina", @draft_event.venue_address
  end

  test "new event form defaults starts_at to noon today" do
    sign_in_as(@viewer)
    travel_to Time.zone.parse("2026-05-19 09:30") do
      get new_event_path
      assert_response :success
      assert_includes response.body, "2026-05-19T12:00"
    end
  end

  test "signed in user can create event as draft" do
    sign_in_as(@viewer)
    assert_difference "Event.count" do
      post events_path, params: {
        event: {
          title: "New Event",
          starts_at: 1.week.from_now,
          description: "Event description"
        }
      }
    end
    event = Event.last
    assert_not event.published?
    assert_equal @viewer, event.user
    assert_redirected_to event_path(event)
  end

  # Edit tests
  test "event owner can edit their event" do
    sign_in_as(@viewer)
    get edit_event_path(@draft_event)
    assert_response :success
  end

  test "editor can edit any event" do
    sign_in_as(@editor)
    get edit_event_path(@draft_event)
    assert_response :success
  end

  test "other viewer cannot edit event they dont own" do
    other_viewer = User.create!(email_address: "other@test.com", password: "password", role: :viewer)
    sign_in_as(other_viewer)
    get edit_event_path(@draft_event)
    assert_redirected_to root_path
  end

  # Update tests
  test "event owner can update their event" do
    sign_in_as(@viewer)
    patch event_path(@draft_event), params: {
      event: { title: "Updated Title" }
    }
    assert_redirected_to event_path(@draft_event)
    @draft_event.reload
    assert_equal "Updated Title", @draft_event.title
  end

  test "viewer cannot publish their own event" do
    sign_in_as(@viewer)
    patch event_path(@draft_event), params: {
      event: { published: true }
    }
    @draft_event.reload
    assert_not @draft_event.published?
  end

  # Publish tests
  test "editor can publish event" do
    sign_in_as(@editor)
    patch publish_event_path(@draft_event)
    assert_redirected_to event_path(@draft_event)
    @draft_event.reload
    assert @draft_event.published?
  end

  test "viewer cannot publish event" do
    sign_in_as(@viewer)
    patch publish_event_path(@draft_event)
    assert_redirected_to root_path
    @draft_event.reload
    assert_not @draft_event.published?
  end

  test "editor can unpublish event" do
    sign_in_as(@editor)
    patch unpublish_event_path(@published_event)
    assert_redirected_to event_path(@published_event)
    @published_event.reload
    assert_not @published_event.published?
  end

  # User reassignment tests
  test "editor can reassign event to another user" do
    sign_in_as(@editor)
    other_viewer = users(:owner)
    patch event_path(@draft_event), params: {
      event: { user_id: other_viewer.id }
    }
    assert_redirected_to event_path(@draft_event)
    @draft_event.reload
    assert_equal other_viewer, @draft_event.user
  end

  test "viewer cannot reassign event user" do
    sign_in_as(@viewer)
    original_user = @draft_event.user
    patch event_path(@draft_event), params: {
      event: { user_id: users(:editor).id }
    }
    @draft_event.reload
    assert_equal original_user, @draft_event.user
  end

  # Delete tests
  test "owner can delete any event" do
    sign_in_as(@owner)
    assert_difference "Event.count", -1 do
      delete event_path(@draft_event)
    end
    assert_redirected_to events_path
  end

  test "viewer can delete their own event" do
    sign_in_as(@viewer)
    assert_difference "Event.count", -1 do
      delete event_path(@draft_event)
    end
  end

  test "viewer cannot delete event they dont own" do
    other_viewer = User.create!(email_address: "other2@test.com", password: "password", role: :viewer)
    sign_in_as(other_viewer)
    assert_no_difference "Event.count" do
      delete event_path(@draft_event)
    end
    assert_redirected_to root_path
  end

  test "ticketed event shows get tickets while the box office is open" do
    get event_path(events(:ticketed_event))
    assert_match "Get Tickets", response.body
  end

  test "ticketed event shows sales closed once the box office closes" do
    event = events(:ticketed_event)
    event.update!(box_office_closed_manually: true)
    get event_path(event)
    assert_no_match "Get Tickets", response.body
    assert_match "Online sales closed", response.body
  end
end
