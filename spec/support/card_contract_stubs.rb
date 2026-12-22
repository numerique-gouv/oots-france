# The contract as the request card meets it, inside the process: the
# resolution first, then the demand, the state and the confirmation that
# `DemoContractStubs` already answers.
module CardContractStubs
  CARD_REQUIREMENT = 'https://sr.acc.oots.tech.ec.europa.eu/requirements/7e4b4c5a-0000-4000-8000-000000000001'.freeze
  DIPLOMA = 'https://sr.acc.oots.tech.ec.europa.eu/evidencetypes/1a2b3c4d-0000-4000-8000-000000000001'.freeze
  TRANSCRIPT = 'https://sr.acc.oots.tech.ec.europa.eu/evidencetypes/1a2b3c4d-0000-4000-8000-000000000002'.freeze
  PORTAL_ORIGIN = 'https://demarche.exemple.fr'.freeze
  PORTAL_PAGE = "#{PORTAL_ORIGIN}/candidature/pieces?etape=3".freeze
  RESOLUTION_PATH = '/api/v1/resolution'.freeze

  def card_type(id = DIPLOMA, label: 'Diploma', status: 'requestable', provider: 'Ministère de l’Éducation',
                questions: nil)
    entry = { id:, label:, language: 'EN', status: }
    entry[:provider] = { name: provider, language: 'FR' } if provider && status != 'no_provider'
    entry[:questions] = questions if questions
    entry
  end

  def resolution_body(*combinations, country: 'FR', requirement: CARD_REQUIREMENT,
                      descriptions: { 'EN' => 'Proof of tertiary education diploma/certificate/degree', 'FR' => 'Diplôme' })
    combinations = [[card_type]] if combinations.empty?
    {
      procedureCode: 'T1', countryCode: country,
      requirements: [{ id: requirement, descriptions:,
                       evidenceTypeLists: combinations.each_with_index.map { |types, index| { id: "liste-#{index + 1}", types: } } }],
    }
  end

  # Answered whatever the query asks, unless `query` narrows it.
  def stub_resolution(body = resolution_body, status: 200, query: nil)
    stub = stub_request(:get, /\A#{Regexp.escape(Settings.oots_france_url)}#{RESOLUTION_PATH}/)
    stub = stub.with(query: hash_including(query)) if query
    stub.to_return(status:, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  # The resolution asked in the country given.
  def resolution_requested_in(country)
    a_request(:get, /#{RESOLUTION_PATH}/o).with(query: hash_including('countryCode' => country))
  end

  # The registration whose origin may frame the card.
  def register_portal(origins: [PORTAL_ORIGIN], procedures: { 'T1' => nil })
    RequesterRegistration.register!(siret: '00000000000009', name: 'Portail', jwks_url: 'https://demarche.exemple.fr/cles',
      delivery_url: 'https://demarche.exemple.fr/oots/document', origins:, procedures:)
  end

  def card_parameters(**overrides)
    { procedure: 'T1', origin: PORTAL_ORIGIN, page: PORTAL_PAGE, lang: 'fr' }.merge(overrides)
  end

  # A call token as the portal's route seals it: the card only reads its claim.
  def card_call_token(exchange_id) = JWT.encode({ 'exchange' => exchange_id }, nil, 'none')

  # What the button carries of what the card showed.
  def card_named(*types)
    types = [card_type] if types.empty?
    { 'requirement' => CARD_REQUIREMENT, 'label' => 'Proof of tertiary education diploma/certificate/degree',
      'language' => 'EN', 'evidence_type_list' => 'liste-1',
      'types' => types.map do |type|
        { 'id' => type[:id], 'label' => type[:label], 'language' => 'EN',
          'provider' => type.dig(:provider, :name), 'provider_language' => 'FR' }
      end }
  end

  def card_request(exchange_id = DemoContractStubs::ACCEPTED_EXCHANGE, **attributes)
    Card::Request.create!(exchange_id:, procedure_code: 'T1', country_code: 'FR', requirement_id: CARD_REQUIREMENT,
      evidence_type_id: DIPLOMA, evidence_type_list_id: 'liste-1', combination: card_named, **attributes)
  end
end
