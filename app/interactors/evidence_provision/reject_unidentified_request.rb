module EvidenceProvision
  # No answer goes back: chapter 4.7 has a response reuse the `ExchangeId` of
  # its request, so there is none to build a conformant one with. The journal is
  # therefore the only place the decision can be read afterwards.
  class RejectUnidentifiedRequest < ApplicationInteractor
    def call
      return if context.message.identified?

      reason = I18n.t('interactors.evidence_provision.reject_unidentified_request.unidentified')
      journal(reason)

      raise UnreadableMessageError, reason
    end

    private

    def journal(reason)
      audit_trail.request_refused(
        requester_id: readable { request.requester.id },
        procedure_code: readable { request.procedure_code },
        country_code: readable { request.requester.address.country },
        reason:,
      )
    end

    def request = context.message.body
  end
end
