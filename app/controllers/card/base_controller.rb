module Card
  # No session and no forgery token: framed by a third party, a cookie of theirs would be a
  # third-party cookie, and nothing here acts on an authority the browser carries — a request
  # leaves only under the beneficiary token the portal seals for it.
  #
  # Framed only by the origins the registrations carrying the procedure declare (OOTS-351 RG2),
  # and outside production under `00` by the pages of the workstation (`TestRequester`):
  # `frame-ancestors`, and no `X-Frame-Options`, which would forbid any framing whatever the
  # policy says. A page the loader did not place from such an origin may be framed by any origin
  # (OOTS-499 RG2): it says only that OOTS is unavailable and why, and the fragments answer it
  # with no body.
  class BaseController < ApplicationController
    include BuildsRequestCards
    include CountsCalls

    self.allow_forgery_protection = false

    layout 'card'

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

    def render_fragment(component)
      response.set_header('Deferred-Fragment', '1')
      render component, layout: false
    end

    def answer_with_card(chosen)
      wording = wording_for(chosen)
      return head(:bad_gateway) if wording.unavailable?

      render_fragment card_component(wording, carried: chosen, zone: offered_zone(wording, carried: chosen))
    end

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

    def throttle
      refuse_rate if calls_exceeded?('card')
    end

    def refuse_rate
      announce_retry
      action_name == 'show' ? render_unavailable(:rate_limited, status: :too_many_requests) : head(:too_many_requests)
    end

    def render_unavailable(reason, status: :ok)
      render 'card/cards/unavailable', locals: { reason: }, status:
    end

    def refuse_fragment = head(:unprocessable_content)
  end
end
