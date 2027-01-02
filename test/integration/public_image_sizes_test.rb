require "test_helper"
require "vips"

class PublicImageSizesTest < ActionDispatch::IntegrationTest
  setup do
    @post = posts(:one)
    @project = posts(:project_one)
    @event = events(:published_event)
    @profile = profiles(:owner_profile)
    @profile.update!(public_gallery: true)
  end

  test "news, project and event pictures are resized on their list and their own page" do
    attach_photo(@post.featured_image)
    attach_photo(@project.featured_image)
    attach_photo(@event.image)

    [ posts_path, post_path(@post), projects_path, project_path(@project), events_path, event_path(@event) ].each do |path|
      assert_resized_images path
    end
  end

  test "events are resized on the upcoming-first list" do
    Flipper.enable(:f269_events_upcoming_first)
    attach_photo(@event.image)

    assert_resized_images events_path
  end

  test "member pictures are resized in the gallery, the directory and on the profile" do
    attach_photo(@profile.avatar)
    @profile.portfolio_images.attach(photo)

    [ artists_path, profiles_path, profile_path(@profile) ].each { |path| assert_resized_images path }
  end

  test "a resized picture is served at its new size and keeps its shape" do
    attach_photo(@post.featured_image)
    get posts_path
    get css_select("article img").first["src"]
    follow_redirect!

    assert_response :success
    served = Vips::Image.new_from_buffer(response.body, "")
    assert_equal [ 1280, 960 ], [ served.width, served.height ]
  end

  test "each size fits its place on the page" do
    attach_photo(@event.image)
    attach_photo(@profile.avatar)
    @profile.portfolio_images.attach(photo)

    assert_equal [ 1280, 960 ], size_of(@event.image.variant(:display))
    assert_equal [ 1000, 750 ], size_of(@profile.avatar.variant(:gallery))
    assert_equal [ 400, 300 ], size_of(@profile.avatar.variant(:thumb))
    assert_equal [ 800, 600 ], size_of(@profile.portfolio_images.first.variant(:tile))
  end

  test "a picture smaller than its place is not enlarged" do
    attach_photo(@post.featured_image, width: 300, height: 200)

    assert_equal [ 300, 200 ], size_of(@post.featured_image.variant(:display))
  end

  test "pictures that can't be resized faithfully are shown as uploaded" do
    svg = '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"/>'
    gif = Vips::Image.black(10, 10).write_to_buffer(".gif")
    webp = Vips::Image.black(10, 10, bands: 3).write_to_buffer(".webp")

    { "logo.svg" => [ svg, "image/svg+xml" ], "moving.gif" => [ gif, "image/gif" ], "moving.webp" => [ webp, "image/webp" ] }.each do |filename, (content, type)|
      @post.featured_image.attach(io: StringIO.new(content), filename: filename, content_type: type)
      assert_equal type, @post.featured_image.content_type

      [ posts_path, post_path(@post) ].each do |path|
        get path
        assert_select "img[src*='/blobs/'][src$=?]", filename, { count: 1 }, path
      end
    end
  end

  test "list pictures after the first load only when scrolled to" do
    second_post = Post.create!(title: "Second", user: users(:owner), published_at: 1.day.ago)
    second_project = Post.create!(title: "Second project", user: users(:owner), published_at: 1.day.ago, post_type: :project)
    second_profile = profiles(:editor_profile)
    second_profile.update!(public_gallery: true)
    [ @post, second_post, @project, second_project ].each { |post| attach_photo(post.featured_image) }
    [ @event, events(:ticketed_event) ].each { |event| attach_photo(event.image) }
    [ @profile, second_profile ].each { |profile| attach_photo(profile.avatar) }

    [ posts_path, projects_path, events_path, artists_path, profiles_path ].each { |path| assert_first_image_eager path }

    Flipper.enable(:f269_events_upcoming_first)
    assert_first_image_eager events_path
  end

  test "portfolio pictures after the first load only when scrolled to" do
    2.times { @profile.portfolio_images.attach(photo) }

    assert_first_image_eager profile_path(@profile)
  end

  test "gallery pictures reserve their shape so later ones stay off screen" do
    attach_photo(@profile.avatar)
    @profile.avatar.analyze

    get artists_path

    assert_select "#artist-gallery img[width='3000'][height='2250']"
  end

  test "lists make no extra queries for each picture" do
    lists = {
      posts_path => -> { attach_photo(Post.create!(title: "More", user: users(:owner), published_at: 1.day.ago).featured_image) },
      projects_path => -> { attach_photo(Post.create!(title: "More", user: users(:owner), published_at: 1.day.ago, post_type: :project).featured_image) },
      events_path => -> { attach_photo(Event.create!(title: "More", user: users(:owner), starts_at: 1.day.from_now, published: true).image) },
      artists_path => -> { attach_photo(new_member.avatar) },
      profiles_path => -> { attach_photo(new_member.avatar) }
    }

    lists.each do |path, add_picture|
      add_picture.call
      get path
      before = count_queries { get path }
      3.times { add_picture.call }

      assert_equal before, count_queries { get path }, path
    end
  end

  private

  def photo(width: 3000, height: 2250)
    content = Vips::Image.black(width, height, bands: 3).write_to_buffer(".jpg")
    { io: StringIO.new(content), filename: "photo.jpg", content_type: "image/jpeg" }
  end

  def attach_photo(attachment, **size)
    attachment.attach(photo(**size))
  end

  def new_member
    user = User.create!(email_address: "#{SecureRandom.hex(4)}@example.com", password: "password123")
    Profile.create!(user: user, name: "Member", visible: true, public_gallery: true)
  end

  def size_of(variant)
    variant.processed.image.blob.open { |file| Vips::Image.new_from_file(file.path).size }
  end

  def count_queries(&block)
    count = 0
    # Cached queries count too: the query cache lasts a whole test, so it would hide repeats
    counter = ->(*, payload) { count += 1 unless payload[:name].in?([ "SCHEMA", "TRANSACTION" ]) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end

  def assert_resized_images(path)
    get path

    assert_response :success, path
    assert_select "img[src*='/representations/'][src$='photo.jpg']", { minimum: 1 }, path
    assert_select "img[src*='/blobs/'][src$='photo.jpg']", { count: 0 }, path
  end

  def assert_first_image_eager(path)
    get path

    images = css_select("img[src$='photo.jpg']")
    assert_equal [ nil, "lazy" ], images.map { |image| image["loading"] }, path
  end
end
