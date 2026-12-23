module Directories
  # Stub, tracked as OOTS-58: it stands in for the authorisation the
  # beneficiary should give, which an eIDAS identity will eventually carry.
  class EvidenceRequesters
    def initialize(registrations: RequesterRegistration)
      @registrations = registrations
    end

    def find(id)
      test_requester = TestRequester.find(id)
      return test_requester if test_requester

      registered = registrations.includes(:procedures).find_by(siret: id)
      return registered.to_evidence_requester if registered

      raise EvidenceRequesterNotFound, I18n.t('gateways.directories.evidence_requesters.unknown', id:)
    end

    private

    attr_reader :registrations
  end
end
