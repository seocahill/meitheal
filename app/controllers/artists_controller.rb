class ArtistsController < ApplicationController
  allow_unauthenticated_access

  def index
    @profiles = Profile.in_public_gallery.with_attached_avatar.order(:name)
  end
end
