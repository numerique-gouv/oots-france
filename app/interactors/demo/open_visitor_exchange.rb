module Demo
  # Only for an exchange its visitor opened on the card: chapter 1 §4.2 makes
  # the evidence available « to the specific procedure end-user that issued the
  # query for those evidences ».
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
