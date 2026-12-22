module Card
  # The pages of the request card, which a service provider's portal frames
  # (OOTS-351, decision D1). They hold no session and take no forgery token: framed by a
  # third party, a cookie of theirs would be a third-party cookie, and nothing
  # here acts on an authority the browser carries — a request leaves only under
  # the beneficiary token the portal seals for it.
  #
  # Framed only by the origins the registrations carrying the procedure declare
  # (OOTS-351 RG2): `frame-ancestors`, added to the policy every page carries, and no
  # `X-Frame-Options`, which would forbid any framing whatever the policy says.
  # A page the loader did not place from such an origin may be framed by any
  # origin (OOTS-499 RG2): it says only that OOTS is unavailable and why, and
  # the fragments answer it with no body.
  class BaseController < ApplicationController
    include BuildsRequestCards
    include CountsCalls

    self.allow_forgery_protection = false

    layout 'card'

    # Before anything can answer, the refusal of an unframed page included.
    content_security_policy do |policy|
      ancestors = carried.framed? ? carried.framing_origins : ['*']
      policy.frame_ancestors(*ancestors)
    end

    before_action { request.session_options[:skip] = true }
    before_action :require_framing
    before_action :throttle
    after_action { response.headers.delete('X-Frame-Options') }

    helper_method :carried

    private

    def process_action(...) = I18n.with_locale(carried.language) { super }

    def carried = @carried ||= CardParameters.new(params)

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

    # A page the loader did not place from an origin the procedure's
    # registrations declare: nothing to offer, and the portal's field comes
    # back (OOTS-351 RG2, RG42). Logged, the most likely mistake of an integration being
    # an origin its registration does not declare.
    def require_framing
      return if carried.framed?

      log_unframed
      action_name == 'show' ? render_unavailable(carried.unframed_reason) : refuse_fragment
    end

    # Quoted and cut short: both values come from the query string of anyone.
    def log_unframed
      Rails.logger.warn(LogLine.t('controllers.card.base.unframed', procedure: carried.procedure_code.truncate(20).inspect,
        origin: carried.origin.truncate(200).inspect, reason: carried.unframed_reason))
    end

    # The calls a card makes, counted by the address of the browser that makes
    # them, in one bucket for every gesture of the card: they reach the contract.
    def throttle
      refuse_rate if calls_exceeded?('card')
    end

    def refuse_rate
      announce_retry
      action_name == 'show' ? render_unavailable(:rate_limited, status: :too_many_requests) : head(:too_many_requests)
    end

    # The page that says OOTS unavailable, and to the loader why (OOTS-499 RG1).
    def render_unavailable(reason, status: :ok)
      render 'card/cards/unavailable', locals: { reason: }, status:
    end

    # What a fragment answers when nothing can be offered: the browser keeps
    # what it shows and says the choice got no answer.
    def refuse_fragment = head(:unprocessable_content)
  end
end
