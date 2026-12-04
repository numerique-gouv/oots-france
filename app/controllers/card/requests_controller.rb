module Card
  # The click on « Demander le document »: the request leaves now, under the
  # beneficiary token the frame obtained from the portal for this click, and
  # never without one — no token, and nothing is asked of the contract (RG8).
  #
  # Answered with the zone, as the demonstration's is: the other exchanges of
  # the combination read again under their own call tokens, and the new one
  # said from what the contract accepted.
  class RequestsController < BaseController
    def create
      return refuse_fragment unless carried.framed? && evidence_type

      followed = followed_exchanges
      result = request_evidence if token
      return render_zone(followed + [accepted(result)]) if result&.success?

      render_zone(followed, failures: { uuid => result&.error || { key: :demo_unreachable } })
    end

    private

    def request_evidence
      Card::RequestEvidence.call(procedure_code: carried.procedure_code, country_code: carried.country_code,
        token:, named:, evidence_type:, position:, answers: carried.answers)
    end

    def render_zone(followed, failures: {})
      render_fragment card_zone(named, latest_by_type(followed), carried:, failures:)
    end

    # The acceptance read as the first state of the exchange: the card has no
    # call token for it yet, and the frame asks one for the next reading.
    def accepted(result)
      state = Demo::ContractAnswer.new(status: Demo::ContractAnswer::READABLE, payload: result.answer.payload)
      Followed.new(exchange_id: result.request.exchange_id, request: result.request,
        wording: CardOutcomeWording.new(answer: state, request: result.request))
    end

    def named
      @named ||= begin
        parsed = JSON.parse(params[:lignes].to_s)
        parsed.is_a?(Hash) ? parsed : {}
      rescue JSON::ParserError
        {}
      end
    end

    def evidence_type
      @evidence_type ||= Array(named['types']).grep(Hash).find { |type| EvidenceType.new(id: type['id']).uuid == uuid }
    end

    def position = Array(named['types']).index(evidence_type) + 1

    def uuid = params[:type].to_s

    def token = params[:jeton].presence
  end
end
