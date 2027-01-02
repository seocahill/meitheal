module ImagesHelper
  # Anything else is shown as uploaded: resizing stops a GIF moving, can't be
  # done to an SVG, and turns other formats into PNGs larger than the original.
  RESIZABLE_IMAGE_TYPES = %w[ image/jpeg image/png image/webp ].freeze

  # An uploaded image at one of the sizes named on its model, such as :thumb.
  def sized_image_tag(image, size, **options)
    image_tag image.content_type.in?(RESIZABLE_IMAGE_TYPES) ? image.variant(size) : image, **options
  end
end
