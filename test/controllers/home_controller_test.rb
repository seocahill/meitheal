require "test_helper"

class HomeControllerTest < ActionDispatch::IntegrationTest
  test "home page background is a video with a still behind it when the flag is on" do
    Flipper.enable(:f291_light_home_background)
    get root_path

    assert_response :success
    assert_select "video[autoplay][loop][muted][playsinline][aria-hidden=true]", count: 1
    assert_select "video source[type='video/mp4'][src*=riders-on-savoy]", count: 1
    assert_match(/riders-on-savoy[^']*\.jpg/, css_select("body").first["style"])
    refute_includes response.body, ".gif"
  end

  test "the video is only offered to visitors who have not asked for reduced motion" do
    Flipper.enable(:f291_light_home_background)
    get root_path

    assert_select "video[src]", count: 0
    assert_select "video source", count: 1
    assert_select "video source[media='(prefers-reduced-motion: no-preference)']", count: 1
  end

  test "visitors can pause the background in English and Irish" do
    Flipper.enable(:f291_light_home_background)

    get root_path, params: { locale: "en" }
    assert_select "button[data-background-video-target=button]", text: "Pause background"
    assert_select "[data-background-video-play-label-value='Play background']"

    get root_path, params: { locale: "ga" }
    assert_select "button[data-background-video-target=button]", text: "Cuir an cúlra ar sos"
    assert_select "[data-background-video-play-label-value='Seinn an cúlra']"
  end

  test "home page keeps the animated background when the flag is off" do
    get root_path

    assert_response :success
    assert_match(/riders-on-savoy[^']*\.gif/, css_select("body").first["style"])
    assert_select "video", count: 0
    assert_select "[data-controller=background-video]", count: 0
    assert_select "button", count: 0
  end

  test "visitors keep the animated background while the flag is on only for owners" do
    Flipper.enable_group(:f291_light_home_background, :owners)
    get root_path

    assert_select "video", count: 0
  end

  test "signed-in users go to their dashboard" do
    sign_in_as(users(:viewer))

    get root_path

    assert_redirected_to dashboard_path
  end

  test "visitors see upcoming events only on wide screens with the flag off" do
    get root_path

    assert_response :success
    assert_select "div.hidden.lg\\:flex", text: /Published Workshop/
    assert_select "#upcoming-events-phone", count: 0
  end

  test "visitors on phones see the next three events with the flag on" do
    Flipper.enable(:f270_home_events_on_phones)
    Event.create!(title: "Life Drawing Night", starts_at: 1.day.from_now, venue_name: "The Back Room", published: true, user: users(:editor))

    get root_path

    assert_select "#upcoming-events-phone.lg\\:hidden" do
      assert_select "a[href=?]", events_path, text: "View all events →"
      assert_select "p", text: "Life Drawing Night"
      assert_select "p", text: /The Back Room/
      assert_select "p", text: "Published Workshop"
      assert_select "p", text: "Draft Concert", count: 0
    end
    assert_select "div.hidden.lg\\:flex", text: /Life Drawing Night/
  end

  test "the phone list shows only the next three events with the flag on" do
    Flipper.enable(:f270_home_events_on_phones)
    4.times { |i| Event.create!(title: "Series Night #{i + 1}", starts_at: (i + 1).hours.from_now, published: true, user: users(:editor)) }

    get root_path

    assert_select "#upcoming-events-phone a.group", 3
    assert_select "#upcoming-events-phone p", text: "Series Night 4", count: 0
  end

  test "the phone list is left out when nothing is coming up with the flag on" do
    Flipper.enable(:f270_home_events_on_phones)
    Event.upcoming.destroy_all

    get root_path

    assert_response :success
    assert_select "#upcoming-events-phone", count: 0
  end
end
