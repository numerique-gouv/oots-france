module Demo
  # The call token a portal of the demonstration reads one exchange under,
  # narrowed to it, and only for an exchange its visitor opened on the card,
  # which `PlaceExchange` tells by the `reference`: chapter 1 §4.2 makes the
  # evidence available « to the specific procedure end-user that issued the
  # query for those evidences ».
  #
  # `context.token` is that token, `nil` for someone else's exchange. A
  # contract that cannot be read raises `DemoContractError`, as `PlaceExchange`
  # does.
  class OpenVisitorExchange < ApplicationInteractor
    def call
      token = CallTokenWriter.new.call(context.exchange_id, requester_id: context.requester_id)
      context.token = (token if placed?(token))
    end

    private

    def placed?(token)
      PlaceExchange.call(token:, **context.to_h.slice(:exchange_id, :journey_id, :requirement_uuid,
        :requester_contract)).placed
    end
  end
end
