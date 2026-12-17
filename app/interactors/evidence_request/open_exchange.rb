module EvidenceRequest
  # Records the exchange before anything is sent.
  #
  # Before, and not after: the answer can come back before the submission call
  # has even returned, and an exchange created afterwards would be an exchange
  # the notification cannot find.
  #
  # Chapter 4.4 lets either the Procedure Portal or the Intermediary Platform
  # assign the conversation identifier. The caller supplies it when it is
  # leading one user through several requests — that is what makes them one
  # session — and this side mints one when it does not.
  #
  # Everything the directories resolved is kept with it, in case a
  # correspondent asks for a preview: the second request of chapter 4.9 repeats
  # the first, and `RequestBasis` says why it is not resolved again.
  #
  # The exchange also keeps whether the fake FranceConnect+ attested the
  # beneficiary, which sends the browser opening the preview back to the fake.
  # Only the demonstration procedure is believed: any other requester could
  # otherwise choose the FranceConnect+ its user identifies again by.
  class OpenExchange < ApplicationInteractor
    def call
      context.exchange = Exchange.create!(**opened)
    end

    private

    # `context` is aliased rather than read at each line: each `context.foo` counts
    # twice against `Metrics/AbcSize`.
    def opened
      asked = context

      {
        exchange_id: uuid.next,
        conversation_id: asked.conversation_id.presence || uuid.next,
        procedure_code: asked.procedure_code,
        country_code: asked.country_code,
        evidence_requester_id: asked.requester.id,
        reference: asked.reference,
        request_basis: basis,
        fake_france_connect: attested_by_the_fake?,
      }
    end

    def attested_by_the_fake?
      context.fake_france_connect == true && Demo::Entrance.requester?(context.requester.id)
    end

    def basis
      resolved = context

      RequestBasis.new(
        requirement: resolved.requirement, provider: resolved.provider, recipient: resolved.recipient,
        data_service: resolved.data_service, evidence_type: resolved.evidence_type,
        preview_possible: resolved.preview_possible,
        provider_classifications: resolved.provider_classifications.to_a,
      )
    end
  end
end
