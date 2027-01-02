# Short plain-text summaries, for link previews and search results.
module Summarizable
  SUMMARY_LENGTH = 200
  # Elements that end a line or cell, so the words either side of them are separate.
  BREAKING_ELEMENTS = "h1, h2, h3, h4, h5, h6, p, div, blockquote, pre, li, td, th, br, hr, figcaption"

  private

  def summarize(text)
    text.to_s.squish.truncate(SUMMARY_LENGTH).presence
  end

  # The words of a rich text field, leaving out attachments and their filenames.
  def summarize_rich_text(rich_text)
    summarize_html(rich_text.body&.to_html)
  end

  def summarize_html(html)
    fragment = Nokogiri::HTML.fragment(html.to_s)
    fragment.css(BREAKING_ELEMENTS).each { |element| element.add_next_sibling(" ") }
    summarize(fragment.text)
  end
end
