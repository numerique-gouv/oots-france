module EvidenceRequest
  # Sent on with the two identifiers of the exchange: chapter 1 §7.9 has the
  # link back « include all data elements required for enabling logging for
  # end-to-end correlation ».
  class ReturnToProcedure < ApplicationInteractor
    def call
      exchange = context.exchange

      context.resume_address = resume_address(exchange)
      audit_trail.return_to_procedure(exchange:, location: context.location)
      Card::Request.returned!(exchange.exchange_id)
    end

    private

    # The portal's address may already carry a query.
    def resume_address(exchange)
      address = URI.parse(exchange.resume_location)
      carried = URI.decode_www_form(address.query.to_s)
      address.query = URI.encode_www_form(
        [*carried, ['exchange', exchange.exchange_id], ['conversation', exchange.conversation_id]],
      )

      address.to_s
    end
  end
end
