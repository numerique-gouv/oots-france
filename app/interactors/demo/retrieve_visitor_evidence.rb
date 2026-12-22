module Demo
  # The evidence OOTS-France holds for an exchange a portal's visitor opened,
  # fetched as any portal fetches it (`GET /api/v1/evidence_requests/{exchange}/document`)
  # under a call token narrowed to the exchange (`OpenVisitorExchange`).
  #
  # `context.evidence` is a `RequesterContract::Evidence` that holds a
  # document, `nil` for someone else's exchange or for evidence the contract
  # no longer holds — erased after its term, or never received. Any other
  # answer raises `DemoContractError`.
  class RetrieveVisitorEvidence < ApplicationInteractor
    NOT_HELD = [404, 410].freeze

    def call
      token = OpenVisitorExchange.call(requester_contract: contract,
        **context.to_h.slice(:exchange_id, :journey_id, :requirement_uuid, :requester_id)).token
      context.evidence = token && held(contract.retrieve_evidence(context.exchange_id, token:))
    end

    private

    def held(evidence)
      return evidence if evidence.readable?
      return if NOT_HELD.include?(evidence.status)

      raise DemoContractError, I18n.t('interactors.demo.retrieve_visitor_evidence.unreadable',
        exchange: context.exchange_id, status: evidence.status)
    end

    def contract = context.requester_contract ||= RequesterContract.new
  end
end
