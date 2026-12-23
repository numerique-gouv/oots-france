module EvidenceProvision
  # Chapter 1 §5.2: « A Data Service may respond to requests […] by creating or
  # assembling evidences from data dynamically ». The evidence is issued then,
  # under a fresh identifier (chapter 4.5.2 §3.3).
  class LookUpStudentStatus < ApplicationInteractor
    def call
      case api_particulier.student_status(context.identity, attestation: attestation?)
      in ApiParticulierClient::Found => found then assemble(found)
      in ApiParticulierClient::Unobtainable(exception) then context.exception = exception
      in ApiParticulierClient::NotFound then nil
      end
    end

    private

    def attestation? = context.distribution == StudentStatus::ATTESTATION

    def assemble(found)
      context.document = found.attestation || found.document
      context.evidence_id = uuid.next
      context.evidence_issued_at = clock.now
    end

    def api_particulier = context.api_particulier ||= ApiParticulierClient.new
  end
end
