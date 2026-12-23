module ReturnsFromPreview
  extend ActiveSupport::Concern

  # Chapter 4.9 §5 has the portal present a link, and the answer to the
  # confirmation is the only place that link is ever given: kept, so that the
  # departure page says the same thing at every reload, and so that nothing is
  # confirmed twice.
  def preview_link? = preview_address.present?

  def returned? = returned_at.present?

  def awaiting_return? = preview_link? && !returned?

  # The time spent in the preview space is the user's and not the answer's.
  def waiting_since = returned_at || created_at
end
