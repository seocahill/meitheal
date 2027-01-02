require "test_helper"

class HomeControllerTest < ActionDispatch::IntegrationTest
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
