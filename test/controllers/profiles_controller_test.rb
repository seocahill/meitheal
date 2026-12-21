require "test_helper"

class ProfilesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:owner)
    @editor = users(:editor)
    @viewer = users(:viewer)
    @owner_profile = profiles(:owner_profile)
  end

  # Public directory
  test "index shows visible profiles to public" do
    get profiles_path
    assert_response :success
    assert_includes response.body, @owner_profile.name
  end

  test "index shows total member count in heading and visible count in subheading" do
    get profiles_path
    assert_response :success
    assert_match(/#{Profile.count} Members/, response.body)
    assert_match(/#{Profile.visible.count} members with visible profiles/, response.body)
  end

  test "index hides profiles without any content by default" do
    blank_user = User.create!(email_address: "blank@test.com", password: "password")
    blank = Profile.create!(user: blank_user, name: "Blank Member", visible: true)

    get profiles_path
    assert_not_includes response.body, blank.name
    assert_includes response.body, @owner_profile.name
  end

  test "index can filter by skill" do
    get profiles_path(skill: "administration")
    assert_response :success
    assert_includes response.body, @owner_profile.name
  end

  test "index can search by name" do
    get profiles_path(q: "Admin")
    assert_response :success
    assert_includes response.body, @owner_profile.name
  end

  test "show displays profile to public" do
    get profile_path(@owner_profile)
    assert_response :success
    assert_includes response.body, @owner_profile.name
  end

  test "show redirects for hidden profile" do
    @owner_profile.update!(visible: false)
    get profile_path(@owner_profile)
    assert_redirected_to profiles_path
  end

  # My profile management
  test "my_profile redirects to login when not authenticated" do
    get my_profile_path
    assert_redirected_to new_session_path
  end

  test "my_profile shows form to create profile if none exists" do
    sign_in_as(@viewer)
    get my_profile_path
    assert_response :success
    assert_includes response.body, "Create Your Profile"
  end

  test "my_profile shows edit form if profile exists" do
    sign_in_as(@owner)
    get my_profile_path
    assert_response :success
    assert_includes response.body, "My Account"
  end

  test "user can create their profile" do
    sign_in_as(@viewer)
    assert_difference "Profile.count" do
      post my_profile_path, params: {
        profile: {
          name: "New Artist",
          bio: "I create art",
          skills: "painting, sculpture"
        }
      }
    end
    assert_redirected_to profile_path(Profile.last)
  end

  test "user can update their profile" do
    sign_in_as(@owner)
    patch my_profile_path, params: {
      profile: { name: "Updated Name" }
    }
    assert_redirected_to profile_path(@owner_profile)
    @owner_profile.reload
    assert_equal "Updated Name", @owner_profile.name
  end

  test "members cannot set their own interests" do
    sign_in_as(@owner)
    patch my_profile_path, params: {
      profile: { name: "Updated Name", interests: "film" }
    }
    assert_nil @owner_profile.reload.interests
  end

  test "saving a profile without choosing an image keeps its portfolio" do
    @owner_profile.portfolio_images.attach(fixture_file_upload("sample.png", "image/png"))
    sign_in_as(@owner)

    get my_profile_path
    patch my_profile_path, params: {
      profile: { bio: "A new bio", portfolio_images: submitted_attachment_values("profile[portfolio_images][]") }
    }

    assert_redirected_to profile_path(@owner_profile)
    assert_equal 1, @owner_profile.reload.portfolio_images.count
  end

  test "uploading a portfolio image adds it alongside existing ones" do
    @owner_profile.portfolio_images.attach(fixture_file_upload("sample.png", "image/png"))
    sign_in_as(@owner)

    get my_profile_path
    images = submitted_attachment_values("profile[portfolio_images][]") + [ fixture_file_upload("sample.png", "image/png") ]
    patch my_profile_path, params: {
      profile: { bio: "A new bio", portfolio_images: images }
    }

    assert_equal 2, @owner_profile.reload.portfolio_images.count
  end

  test "an invalid profile save keeps the existing portfolio on the re-rendered form" do
    @owner_profile.portfolio_images.attach(fixture_file_upload("sample.png", "image/png"))
    sign_in_as(@owner)

    get my_profile_path
    images = submitted_attachment_values("profile[portfolio_images][]") + [ fixture_file_upload("sample.png", "image/png") ]
    patch my_profile_path, params: {
      profile: { name: "", portfolio_images: images }
    }
    assert_response :unprocessable_entity

    patch my_profile_path, params: {
      profile: { name: "Fixed Name", portfolio_images: submitted_attachment_values("profile[portfolio_images][]") }
    }
    assert_redirected_to profile_path(@owner_profile)
    assert_equal 1, @owner_profile.reload.portfolio_images.count
  end

  private

  # The values the browser sends for a multiple file field when no new file is chosen
  def submitted_attachment_values(name)
    css_select("input[name='#{name}']").reject { |input| input["type"] == "file" }.map { |input| input["value"] }
  end
end
