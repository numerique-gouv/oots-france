class RequesterRegistration
  # One procedure a registered service provider asks under, and the legal basis
  # of its exemption from the preview where it declares one — chapter 4.5.1
  # §2.6: « The flag is set by the ER, when such an exemption is required for
  # the execution of the specific procedure. »
  class Procedure < ApplicationRecord
    self.table_name = 'requester_registration_procedures'

    belongs_to :registration, class_name: 'RequesterRegistration', foreign_key: :requester_registration_id,
      inverse_of: :procedures

    # `R-EDM-REQ-C003` (FATAL): the `Procedures` list, and `00` beside it.
    validates :procedure_code, inclusion: { in: ProcedureCode::ADMITTED },
      uniqueness: { scope: :requester_registration_id }
    validates :preview_exemption_basis, presence: true, allow_nil: true

    def preview_exempted? = !preview_exemption_basis.nil?
  end
end
