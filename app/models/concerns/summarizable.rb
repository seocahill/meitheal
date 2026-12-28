# Short plain-text summaries, for link previews and search results.
module Summarizable
  SUMMARY_LENGTH = 200

  private

  def summarize(text)
    text.to_s.squish.truncate(SUMMARY_LENGTH).presence
  end

  # The words of a rich text field, leaving out attachments and their filenames.
  def summarize_rich_text(rich_text)
    summarize(rich_text.body&.fragment&.to_plain_text)
  end
end
