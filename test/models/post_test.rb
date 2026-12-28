require "test_helper"

class PostTest < ActiveSupport::TestCase
  test "default post_type is news" do
    post = Post.new(title: "Test", user: users(:owner))
    assert_equal "news", post.post_type
  end

  test "news scope returns only news posts" do
    news_posts = Post.news
    assert news_posts.all?(&:news?)
    assert_not news_posts.any?(&:project?)
  end

  test "project scope returns only project posts" do
    project_posts = Post.project
    assert project_posts.all?(&:project?)
    assert_not project_posts.any?(&:news?)
  end

  test "published scope filters by published_at" do
    published = Post.published
    assert published.all? { |p| p.published_at.present? && p.published_at <= Time.current }
  end

  test "slug is auto-generated from title" do
    post = Post.new(title: "My Great Post", user: users(:owner))
    post.valid?
    assert_equal "my-great-post", post.slug
  end

  test "slug uniqueness generates suffix" do
    Post.create!(title: "Duplicate", slug: "duplicate", user: users(:owner))
    post = Post.new(title: "Duplicate", user: users(:editor))
    post.valid?
    assert_equal "duplicate-1", post.slug
  end

  test "summary is the excerpt when there is one" do
    assert_equal "This is test post one", posts(:one).summary
  end

  test "summary falls back to the body as plain text without attachments" do
    post = posts(:one)
    image = ActiveStorage::Blob.create_and_upload!(io: file_fixture("sample.png").open, filename: "sample.png", content_type: "image/png")
    post.update!(excerpt: nil, body: "<h1>Open day</h1><p>All welcome</p>#{ActionText::Attachment.from_attachable(image).to_html}")

    assert_equal "Open day All welcome", post.reload.summary
  end

  test "summary keeps the words of separate headings, table cells and lines apart" do
    post = posts(:one)
    post.update!(excerpt: nil, body: "<h2>Build a <b>boat</b>, slowly</h2><p>Saturday<br>Sunday</p>" \
      "<table><tbody><tr><th>Mon</th><td>9am</td></tr></tbody></table><ul><li>Oars</li><li>Rope</li></ul>")

    assert_equal "Build a boat, slowly Saturday Sunday Mon 9am Oars Rope", post.reload.summary
  end

  test "summary is short" do
    assert_equal 200, Post.new(excerpt: "word " * 100).summary.length
  end

  test "summary is nil without an excerpt or body" do
    assert_nil Post.new.summary
  end
end
