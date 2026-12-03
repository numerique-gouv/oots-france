module Directories
  # The French service providers allowed to ask this deployment for evidence,
  # indexed by SIRET: those registered in the database, then the two entrances
  # of the demonstration procedure, which `DONNEES_REQUETEURS` declares. Any
  # other SIRET that variable declares is ignored.
  #
  # Stub, tracked as OOTS-58: it stands in for the authorisation the
  # beneficiary should give, which an eIDAS identity will eventually carry.
  #
  # The demonstration asks under every procedure it offers, and never without
  # the preview. Each of its entries declares one address, under which the keys
  # and the delivery have fixed paths.
  #
  # The French keys of the JSON are an operations contract, as in
  # Directories::CommonServices.
  class EvidenceRequesters
    DEMO_KEYS_PATH = '/auth/cles_publiques'.freeze
    DEMO_DELIVERY_PATH = '/oots/document'.freeze

    # The two settings read only when the database knows nobody: a request from
    # a registered provider does not depend on the demonstration's variables.
    def initialize(data = nil, demo_ids: nil, registrations: RequesterRegistration)
      @data = data
      @demo_ids = demo_ids
      @registrations = registrations
    end

    def find(id)
      registered = registrations.includes(:procedures).find_by(siret: id)
      return registered.to_evidence_requester if registered

      demo(id) || raise(EvidenceRequesterNotFound, I18n.t('gateways.directories.evidence_requesters.unknown', id:))
    end

    private

    attr_reader :registrations

    def data = @data ||= Settings.evidence_requesters_data

    def demo_ids = @demo_ids ||= [Settings.demo_requester_id, Settings.public_demo_requester_id]

    def demo(id)
      return unless id.in?(demo_ids)

      entry = data[id]
      return if entry.nil?

      url = entry['url']
      EvidenceRequester.french(id:, name: entry['nom'], jwks_url: "#{url}#{DEMO_KEYS_PATH}",
        delivery_url: "#{url}#{DEMO_DELIVERY_PATH}", procedure_codes: ProcedureCode::ADMITTED)
    end
  end
end
