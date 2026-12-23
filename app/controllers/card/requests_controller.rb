module Card
  class RequestsController < BaseController
    def create
      return refuse_unnamed unless carried.evidence_type

      followed = followed_exchanges
      return render_zone(followed) if already_asked?(followed)

      result = token ? request_evidence : log_tokenless
      result&.success? ? render_zone(followed + [accepted(result)]) : render_refused(followed, result)
    end

    private

    def request_evidence
      Card::RequestEvidence.call(procedure_code: carried.procedure_code, country_code: carried.country_code,
        token:, named: carried.named, evidence_type: carried.evidence_type, position: carried.position,
        answers: carried.answers, **demonstration_parameters)
    end

    def demonstration_parameters
      { specification: carried.specification, outside_procedure: carried.outside_procedure? }
    end

    def render_refused(followed, result)
      render_zone(followed, failures: { carried.evidence_type_uuid => result&.error || { key: :token_route_failed } })
    end

    def render_zone(followed, failures: {})
      render_fragment card_zone(carried.named, followed, carried:, failures:)
    end

    # Asking again is a new exchange (chapter 4.4 §4.1), which only an ending without a document
    # leaves to the user.
    def already_asked?(followed)
      return true unless remembered?(followed)

      latest_by_type(followed)[carried.evidence_type['id']]&.wording&.holds_country?
    end

    def accepted(result)
      state = Demo::ContractAnswer.new(status: Demo::ContractAnswer::READABLE, payload: result.answer.payload)
      Followed.new(exchange_id: result.request.exchange_id, answer: state, request: result.request,
        wording: CardOutcomeWording.new(answer: state, request: result.request))
    end

    def refuse_unnamed
      Rails.logger.warn(LogLine.t('controllers.card.requests.unnamed', type: carried.evidence_type_uuid))
      refuse_fragment
    end

    def log_tokenless
      Rails.logger.warn(LogLine.t('controllers.card.requests.tokenless'))
      nil
    end

    def token = params[:token].presence
  end
end
