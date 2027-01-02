require "test_helper"

class PublicPageMetadataTest < ActionDispatch::IntegrationTest
  test "each public page has its own title" do
    {
      posts_path => "News & Updates", events_path => "Events", artists_path => "Artist Gallery",
      contact_path => "Contact us", newsletter_page_path => "Newsletter", faq_path => "FAQs",
      projects_path => "Projects", calendar_path => "Bookings", funding_opportunities_path => "Funding",
      profiles_path => "Members", new_registration_path => "Join us", new_session_path => "Sign In",
      new_password_path => "Forgot your password?",
      post_path(posts(:one)) => "Test Post One", project_path(posts(:project_one)) => "Test Project One",
      page_path("about") => "About NCF",
      funding_opportunity_path(funding_opportunities(:arts_council_grant)) => funding_opportunities(:arts_council_grant).title
    }.each do |path, title|
      get path

      assert_response :success, path
      assert_select "head title", { count: 1, text: "#{title} | THENCF" }, path
    end
  end

  test "the upcoming-first events page has its own title" do
    Flipper.enable(:f269_events_upcoming_first)
    get events_path

    assert_select "head title", { count: 1, text: "Events | THENCF" }
  end

  test "titles escape markup once" do
    posts(:one).update!(title: "Tea & <b>cake</b>")
    get post_path(posts(:one))

    assert_select "head title", text: "Tea & <b>cake</b> | THENCF"
  end

  test "a member's profile title does not put their name in search results" do
    get profile_path(profiles(:owner_profile))

    assert_response :success
    assert_select "head title", text: "Members | THENCF"
    assert_no_preview
  end

  test "pages say which language they are in" do
    [ root_path, posts_path ].each do |path|
      get path, params: { locale: "en" }
      assert_select "html[lang=en]"

      get path, params: { locale: "ga" }
      assert_select "html[lang=ga]"
    end
  end

  test "admin pages say which language they are in" do
    sign_in_as(users(:owner))
    get admin_faqs_path

    assert_response :success
    assert_select "html[lang=en]"
  end

  test "an English page shown to Irish speakers is marked as English" do
    page = Page.create!(title: "House rules", slug: "house-rules", locale: "en", visibility: :published)
    get ga_page_path(page.slug)

    assert_select "html[lang=ga] article[lang=en]"
    assert_select "meta[property='og:url'][content=?]", page_url(page.slug)
  end

  test "an Irish page is marked as Irish and shared at its Irish address" do
    get ga_page_path("about")

    assert_select "html[lang=ga] article[lang=ga]"
    assert_select "meta[property='og:url'][content=?]", ga_page_url("about")
  end

  test "news posts have a link preview from their excerpt" do
    get post_path(posts(:one))

    assert_preview title: "Test Post One", url: post_url(posts(:one)), description: "This is test post one"
    assert_select "meta[property='og:image']", count: 0
  end

  test "projects have a link preview from their body when there is no excerpt" do
    project = posts(:project_one)
    project.update!(excerpt: "", body: "<p>Build a boat</p><p>Launch &amp; row it</p>")
    get project_path(project)

    assert_preview title: "Test Project One", url: project_url(project), description: "Build a boat Launch & row it"
  end

  test "a project opened at a news address is shared at its project address" do
    get post_path(posts(:project_one))

    assert_select "meta[property='og:url'][content=?]", project_url(posts(:project_one))
  end

  test "static pages have a link preview from their content" do
    get page_path("about")

    assert_preview title: "About NCF", url: page_url("about"), description: "About NCF..."
  end

  test "events have a meta description" do
    get event_path(events(:published_event))

    assert_select "meta[name=description][content=?]", "A published event visible to all"
  end

  test "link previews use the featured image" do
    [ [ posts(:one), post_path(posts(:one)) ], [ posts(:project_one), project_path(posts(:project_one)) ] ].each do |post, path|
      post.featured_image.attach(fixture_file_upload("sample.png", "image/png"))
      get path

      assert_select "meta[property='og:image'][content^='http://www.example.com/rails/active_storage/']"
      assert_select "meta[name='twitter:card'][content='summary_large_image']"
    end
  end

  test "an image that cannot be resized is left out of the link preview" do
    svg = { io: StringIO.new("<svg xmlns='http://www.w3.org/2000/svg'/>"), filename: "logo.svg", content_type: "image/svg+xml" }
    posts(:one).featured_image.attach(svg)
    get post_path(posts(:one))

    assert_response :success
    assert_select "meta[property='og:image']", count: 0
    assert_select "meta[name='twitter:card'][content='summary']"
  end

  test "drafts and members-only pages have no link preview" do
    sign_in_as(users(:editor))

    [ project_path(posts(:project_draft)), page_path("draft"), page_path("members-only") ].each do |path|
      get path

      assert_response :success, path
      assert_no_preview
    end

    posts(:one).update!(published_at: nil)
    get post_path(posts(:one))
    assert_response :success
    assert_no_preview
  end

  test "draft events have no link preview" do
    sign_in_as(users(:editor))
    get event_path(events(:draft_event))

    assert_response :success
    assert_no_preview
  end

  test "the contact page map has a name" do
    get contact_path

    assert_select "iframe[title=?]", "Location"
  end

  private

  def assert_preview(title:, url:, description:)
    assert_select "meta[property='og:title'][content=?]", title
    assert_select "meta[property='og:url'][content=?]", url
    assert_select "meta[property='og:description'][content=?]", description
    assert_select "meta[name=description][content=?]", description
  end

  def assert_no_preview
    assert_select "meta[property^='og:']", count: 0
    assert_select "meta[name=description]", count: 0
  end
end
