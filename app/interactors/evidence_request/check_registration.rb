module EvidenceRequest
  # What the registration of the requester allows, asked before any directory
  # is: nothing is resolved, and nothing sent, for a request it does not.
  #
  # Chapter 1 §7.9: « Mechanisms must be in place to ensure that Online
  # Procedure Portals may only request pieces of evidence that are lawful in the
  # context of the electronic procedure that the user is executing. » And
  # chapter 4.5.1 §2.6 has `PossibilityForPreview` false only « when such an
  # exemption is required for the execution of the specific procedure ».
  class CheckRegistration < ApplicationInteractor
    def call
      requester = context.requester
      procedure_code = context.procedure_code

      return refuse(:procedure_not_registered, procedure_code) unless requester.procedure_registered?(procedure_code)
      return if context.preview_possible || requester.preview_exempted?(procedure_code)

      refuse(:exemption_not_declared, procedure_code)
    end

    private

    def refuse(key, procedure_code)
      fail_with_error(key, errors: [I18n.t("interactors.evidence_request.check_registration.#{key}", procedure_code:)])
    end
  end
end
