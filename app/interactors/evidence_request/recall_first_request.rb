module EvidenceRequest
  # So that `SendToGateway` builds the second request of a preview from what the
  # first was built from — chapter 4.9 §2 step 12: « For all rim:Slots except
  # IssueDateTime, this evidence request have the same content as the first
  # request ».
  class RecallFirstRequest < ApplicationInteractor
    def call
      exchange = context.exchange

      recalled(exchange.request_basis).merge(procedure_code: exchange.procedure_code)
        .each { |name, value| context[name] = value }
    end

    private

    def recalled(basis)
      {
        requirement: basis.requirement, provider: basis.provider, recipient: basis.recipient,
        data_service: basis.data_service, evidence_type: basis.evidence_type,
        preview_possible: basis.preview_possible, provider_classifications: answered(basis.provider_classifications),
      }
    end

    def answered(classifications)
      given = EvidenceProviderClassification.answers_for(classifications, context.provider_classification_answers)

      classifications.map { |classification| classification.answered(given[classification.id]) }
    end
  end
end
