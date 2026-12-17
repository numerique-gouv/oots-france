# The journey every address of the demonstration past the sign-in rests on — the
# identity the authentication attested, and the walk it opened — and the one
# condition they all refuse to render without.
#
# The two are written of a single gesture, in `FranceConnectController` — the
# journey in the session, the identity in the cookies of `DemoIdentityCookie` —
# and neither means anything without the other: the journey is what the
# register of the cards is kept under, and the identity is what each of their
# requests carries. A browser holding one alone is sent back to identify
# itself rather than rendered.
#
# The same validity on the way out as on the way in: what
# `Demo::CompleteIdentification` refused to hold, these pages refuse to show. A
# session written under an earlier shape would otherwise render as a form with
# blank rows, or seal a beneficiary token naming nobody — neither of which any
# layer below would notice.
#
# A journey plays one line and one procedure, from its opening to the next
# identification, and its pages live under their two segments: one opened under
# another line or another procedure is not a page of this walk, and is sent back
# to the screen the line is chosen on.
module HoldsDemoJourney
  extend ActiveSupport::Concern
  include ReadsDemoJourney

  included do
    before_action :require_journey
    helper_method :demo_specification
  end

  private

  def demo_specification = journey.specification

  # A card of the documents page, on the exchanges the register of the journey
  # holds for its requirement.
  def request_card(requirement_uuid:, requirement_id:, added:)
    DemoRequestCard.new(requirement_uuid:, requirement_id:, added:,
      exchanges: ::Demo::Request.exchanges(journey_id: journey.id, requirement_uuid:))
  end

  def require_journey
    redirect_to demo_path(:root) unless journey_held? && walked_line?
  end
end
