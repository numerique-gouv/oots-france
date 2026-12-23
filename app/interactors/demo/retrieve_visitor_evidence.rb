module Demo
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
