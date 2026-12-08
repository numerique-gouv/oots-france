# A request whose correspondent asked for a preview, as a portal keeps it: the
# link it presented, and whether the user came back from it. The demonstration
# procedure and the request card keep the same, and `DemoOutcomeWording` reads
# either.
module ReturnsFromPreview
  extend ActiveSupport::Concern

  # Chapter 4.9 §5 has the portal present a link, and the answer to the
  # confirmation is the only place that link is ever given: kept, so that the
  # departure page says the same thing at every reload, and so that nothing is
  # confirmed twice.
  def preview_link? = preview_address.present?

  def returned? = returned_at.present?

  # The departure page stands while the user has somewhere to go and has not
  # come back from it.
  def awaiting_return? = preview_link? && !returned?

  # What the screen's deadline counts from: the click, or the return from the
  # preview space, the time spent there being the user's and not the answer's.
  def waiting_since = returned_at || created_at
end
