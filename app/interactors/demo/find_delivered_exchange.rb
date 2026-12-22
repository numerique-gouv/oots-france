module Demo
  # The first of the exchanges a portal's card opened whose evidence the
  # contract says `delivered`, among those the address of the form names
  # (`oots_exchange`): what the example procedure accepts as the diploma
  # retrieved (OOTS-408 RG23). Learnt from the contract alone, under a call
  # token of the portal's — RG29 forbids it any other way —, and only for an
  # exchange its visitor opened (`OpenVisitorExchange`).
  #
  # `context.exchange_id` is that exchange, `nil` when none is. A contract that
  # cannot be read raises `DemoContractError`.
  class FindDeliveredExchange < ApplicationInteractor
    DELIVERED = 'delivered'.freeze

    # The address of the form is the visitor's to write: each candidate costs
    # a signature and a call to the contract.
    MAXIMUM_CANDIDATES = 10

    def call
      context.exchange_id = candidates.find { |exchange_id| delivered?(exchange_id) }
    end

    private

    def candidates = Array(context.exchange_ids).grep(::Card::Request::EXCHANGE_ID).uniq.first(MAXIMUM_CANDIDATES)

    def delivered?(exchange_id)
      token = OpenVisitorExchange.call(exchange_id:, requester_contract: contract,
        **context.to_h.slice(:journey_id, :requirement_uuid, :requester_id)).token
      return false unless token

      state = contract.read_state(exchange_id, token:)
      raise DemoContractError, unreadable(exchange_id, state) unless state.readable?

      state.payload['status'] == DELIVERED
    end

    def unreadable(exchange_id, state)
      I18n.t('interactors.demo.find_delivered_exchange.unreadable', exchange: exchange_id, status: state.status, error: state.error)
    end

    def contract = context.requester_contract ||= RequesterContract.new
  end
end
