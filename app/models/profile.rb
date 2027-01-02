class Profile < ApplicationRecord
  belongs_to :user
  # Each size is about twice the largest it is shown at, for high-density screens
  has_one_attached :avatar do |image|
    image.variant :thumb, resize_to_limit: [ 400, 400 ]
    image.variant :gallery, resize_to_limit: [ 1000, nil ]
  end
  has_many_attached :portfolio_images do |image|
    image.variant :tile, resize_to_limit: [ 800, 800 ]
  end

  validates :user_id, uniqueness: true
  validates :name, presence: true
  validates :website, format: { with: /\Ahttps?:\/\/\S+\z/i, message: "must be a valid http or https URL" }, allow_blank: true

  scope :visible, -> { where(visible: true) }
  scope :in_public_gallery, -> { where(public_gallery: true) }
  scope :with_content, -> {
    left_joins(:avatar_attachment).where(
      "active_storage_attachments.id IS NOT NULL " \
      "OR (bio IS NOT NULL AND bio != '') " \
      "OR (skills IS NOT NULL AND skills != '') " \
      "OR (website IS NOT NULL AND website != '') " \
      "OR (location IS NOT NULL AND location != '')"
    ).distinct
  }
  scope :with_skill, ->(skill) { where("skills LIKE ?", "%#{skill}%") }
  # Interests are set by admins to target communications; members can't see or edit them.
  scope :with_interest, ->(interest) {
    where("',' || REPLACE(interests, ', ', ',') || ',' LIKE ? ESCAPE '\\'", "%,#{sanitize_sql_like(interest)},%")
  }
  scope :search, ->(query) {
    where("profiles.name LIKE ? OR profiles.bio LIKE ?", "%#{query}%", "%#{query}%")
  }

  def skills_list
    split_list(skills)
  end

  def self.interest_tags
    select(:interests).flat_map(&:interests_list).uniq.sort
  end

  # The profiles in each interest, by name: { "music" => [ profile, ... ] }.
  def self.interest_groups
    where.not(interests: [ nil, "" ]).order(:name).each_with_object({}) do |profile, groups|
      profile.interests_list.each { |tag| (groups[tag] ||= []) << profile }
    end
  end

  def interests_list
    split_list(interests)
  end

  private

  def split_list(value)
    return [] if value.blank?
    value.split(",").map(&:strip)
  end
end
