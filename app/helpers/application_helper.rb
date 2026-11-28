module ApplicationHelper
  # Returns the path to switch to the other language.
  def switch_locale_path_for_other_language
    switch_locale_path(I18n.locale == :ga ? :en : :ga)
  end

  # Returns CSS classes for a sidebar nav link, adding active state when
  # the current request matches any of the given controller path prefixes.
  def sidebar_nav_class(*controller_paths)
    active = controller_paths.any? { |p| controller_path.start_with?(p) }
    "sidebar-nav-link#{" sidebar-nav-active" if active}"
  end

  # Open Graph and Twitter card tags so chat apps and social networks can
  # unfurl a shared link. The image must be an absolute URL because crawlers
  # fetch it without our host context; it is sized to the 1200x630 cards
  # these apps display.
  def link_preview_tags(title:, url:, description: nil, image: nil)
    tags = [
      tag.meta(property: "og:site_name", content: "THENCF"),
      tag.meta(property: "og:type", content: "website"),
      tag.meta(property: "og:title", content: title),
      tag.meta(property: "og:url", content: url),
      tag.meta(name: "twitter:card", content: image ? "summary_large_image" : "summary")
    ]
    tags << tag.meta(property: "og:description", content: description) if description.present?
    tags << tag.meta(property: "og:image", content: polymorphic_url(image.variant(resize_to_limit: [ 1200, 630 ]))) if image
    safe_join(tags, "\n")
  end

  # Returns an inline SVG QR code for the given URL.
  def qr_code_svg(url, size: 6)
    RQRCode::QRCode.new(url).as_svg(
      module_size: size,
      use_path: true,
      standalone: true
    ).html_safe
  end
end
