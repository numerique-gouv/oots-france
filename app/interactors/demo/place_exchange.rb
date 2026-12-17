module Demo
  # Whether an exchange belongs to one card of one journey, and holds it in the
  # register the first time it does: the procedure reads the state under a call
  # token of its own, and the exchange is the card's when that state gives back
  # the `reference` its beneficiary token sealed (OOTS-395 RG21) — chapter 1
  # §4.2 makes the evidence available « to the specific procedure end-user that
  # issued the query for those evidences ».
  #
  # `context.placed` says the answer. Only a state naming another `reference`,
  # or an exchange the contract does not know, is someone else's; any other
  # refusal — the call token of the procedure refused, an outage — is raised as
  # `DemoContractError`, since it would refuse every card alike.
  class PlaceExchange < ApplicationInteractor
    UNKNOWN = 404

    def call
      context.placed = held? || (ours? && hold)
    end

    private

    def held? = Request.exists?(exchange_id:, journey_id: context.journey_id, requirement_uuid: context.requirement_uuid)

    def ours?
      state = contract.read_state(exchange_id, token: context.token)
      return false if state.status == UNKNOWN
      raise DemoContractError, unreadable(state) unless state.readable?

      state.payload['reference'] == reference
    end

    def unreadable(state)
      I18n.t('interactors.demo.place_exchange.unreadable', exchange: exchange_id, status: state.status, error: state.error)
    end

    def hold
      Request.create_or_find_by!(exchange_id:) do |held|
        held.assign_attributes(journey_id: context.journey_id, requirement_uuid: context.requirement_uuid)
      end
      true
    end

    def reference = Request.reference(journey_id: context.journey_id, requirement_uuid: context.requirement_uuid)

    def exchange_id = context.exchange_id

    def contract = context.requester_contract ||= RequesterContract.new
  end
end
