module Demo
  # The demonstration procedure calling `POST /api/v1/demandes` over HTTP,
  # exactly as the server of a French service provider would.
  #
  # Over HTTP and not through `EvidenceRequest::Fetch`, which sits one method
  # call away: going through the contract is what makes the demonstration prove
  # something. Calling the organizer directly would exercise neither the token,
  # nor the key publication, nor the body a real caller has to get right.
  #
  # `previsualisation` is never sent: absent, the preview is offered, and only
  # « applicable Union or national law » exempts a procedure from it — the SDG
  # regulation, article 14(5) —, none exempting this one.
  class EvidenceRequestClient
    PATH = '/api/v1/demandes'.freeze

    def initialize(connection: Faraday.new)
      @connection = connection
    end

    # No `raise_error` middleware, here or on the state client: a refusal is an
    # answer to a service provider, and the page has to show the status and the
    # message it carried.
    # `requirement_id` names which of the procedure's requirements is being
    # asked for. Optional at the contract, and optional here: `compact` drops it
    # where the page had none to name, and the contract then answers the first
    # requirement the country publishes for.
    #
    # `specification` is the line of the journey, a parameter no French
    # procedure has to set: each screen of the demonstration plays one line.
    #
    # `outside_procedure` asks for the requirement whether or not the Evidence
    # Broker ties it to the procedure, another parameter no French procedure has
    # to set: a card says what it resolved, and the request goes to what it
    # showed.
    #
    # `evidence_type_id` is the type the card named, which the user chose where
    # the country publishes several: the contract asks for that one rather than
    # the first.
    def fetch(procedure_code:, country_code:, token:,
              conversation_id: nil, requirement_id: nil, evidence_type_id: nil, specification: nil,
              outside_procedure: false, provider_classifications: {})
      response = connection.post("#{Settings.oots_france_url}#{PATH}", {
        codeDemarche: procedure_code,
        codePays: country_code,
        idConversation: conversation_id,
        idExigence: requirement_id,
        idTypeJustificatif: evidence_type_id,
        specification:,
        exigenceHorsDemarche: (true if outside_procedure),
        classificationFournisseur: provider_classifications.presence,
      }.compact.to_json, ContractHeaders.call(token))

      ContractAnswer.from(response, path: PATH)
    end

    private

    attr_reader :connection
  end
end
