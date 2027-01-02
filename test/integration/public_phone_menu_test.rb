require "test_helper"

class PublicPhoneMenuTest < ActionDispatch::IntegrationTest
  MENU = "#public-phone-menu"

  test "signed-out visitors get a phone menu with every public section when the flag is on" do
    Flipper.enable(:f289_public_phone_menu)

    [ posts_path, events_path, artists_path, contact_path, newsletter_page_path, faq_path, projects_path, calendar_path ].each do |path|
      get path

      assert_response :success
      assert_equal [ posts_path, events_path, artists_path, calendar_path, projects_path, newsletter_page_path, new_registration_path ],
        css_select("#{MENU} nav a").map { |link| link["href"] }, "phone menu on #{path}"
    end
  end

  test "phone menu button is named, controls the menu and starts closed" do
    Flipper.enable(:f289_public_phone_menu)
    get posts_path

    assert_select "button[aria-label=?][aria-expanded=false][aria-controls=public-phone-menu]", "Open menu"
    assert_select "#{MENU}.hidden button[aria-label=?]", "Close menu"
  end

  test "phone menu marks the section being viewed" do
    Flipper.enable(:f289_public_phone_menu)
    get events_path

    assert_select "#{MENU} a.sidebar-nav-active", count: 1, text: "Events"
  end

  test "phone menu is in Irish for Irish speakers" do
    Flipper.enable(:f289_public_phone_menu)
    get posts_path(locale: "ga")

    assert_select "button[aria-label=?]", "Oscail an roghchlár"
    assert_select "#{MENU} button[aria-label=?]", "Dún an roghchlár"
    assert_select "#{MENU} a", text: "Ballraíocht"
  end

  test "no phone menu when the flag is off" do
    get posts_path

    assert_response :success
    assert_select MENU, count: 0
    assert_select "button[aria-controls]", count: 0
  end

  test "no public phone menu for visitors while the flag is on only for owners" do
    Flipper.enable_group(:f289_public_phone_menu, :owners)
    get posts_path

    assert_select MENU, count: 0
  end

  test "signed-in members keep their own menu" do
    Flipper.enable(:f289_public_phone_menu)
    sign_in_as(users(:viewer))
    get posts_path

    assert_select MENU, count: 0
    assert_select "aside[data-mobile-menu-target=menu]", count: 1
  end

  test "desktop links are the same with the flag on and off" do
    desktop_links = -> { css_select("nav.nav-gradient .md\\:flex a").map(&:to_html) }

    get posts_path
    flag_off = desktop_links.call
    Flipper.enable(:f289_public_phone_menu)
    get posts_path

    assert_equal 6, flag_off.size
    assert_equal flag_off, desktop_links.call
  end
end
