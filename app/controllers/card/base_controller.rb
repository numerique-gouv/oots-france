module Card
  # The pages of the request card, which a service provider's portal frames
  # (decision D1). They hold no session and take no forgery token: framed by a
  # third party, a cookie of theirs would be a third-party cookie, and nothing
  # here acts on an authority the browser carries — a request leaves only under
  # the beneficiary token the portal seals for it.
  #
  # Framed only by the origins the registrations carrying the procedure declare
  # (RG2): `frame-ancestors`, and no `X-Frame-Options`, which would forbid any
  # framing whatever the policy says.
  class BaseController < ApplicationController
    include BuildsRequestCards

    self.allow_forgery_protection = false

    layout 'card'

    before_action { request.session_options[:skip] = true }
    after_action :declare_framing

    helper_method :carried

    private

    def process_action(...) = I18n.with_locale(carried.language) { super }

    def carried = @carried ||= CardParameters.new(params)

    def declare_framing
      response.headers.delete('X-Frame-Options')
      ancestors = carried.framing_origins.presence || ["'none'"]
      response.set_header('Content-Security-Policy', "frame-ancestors #{ancestors.join(' ')}")
    end

    # A fragment the card's controllers splice in, told apart by a header the
    # application sets itself, as the demonstration's are.
    def render_fragment(component)
      response.set_header('Deferred-Fragment', '1')
      render component, layout: false
    end

    # The card alone, as a choice made on it asks, resolved on what was chosen.
    def answer_with_card(chosen)
      wording = wording_for(chosen)
      return head(:bad_gateway) if wording.unavailable?

      render_fragment card_component(wording, carried: chosen, zone: offered_zone(wording, carried: chosen))
    end

    # Anything the page did not frame from a registered origin, or a procedure
    # whose resolution is refused: nothing to offer, and the portal's field
    # comes back (RG34, RG42).
    def refuse_fragment = head(:unprocessable_content)
  end
end
