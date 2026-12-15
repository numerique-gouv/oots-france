require 'rails_helper'

RSpec.describe ContractDescription do
  let(:document) { described_class.document }
  let(:schemer) { JSONSchemer.openapi(document) }
  let(:schemas) { document.dig('components', 'schemas') }

  def operations
    document.fetch('paths').flat_map do |path, verbs|
      verbs.slice(*%w[get post put patch delete]).map { |verb, operation| [path, verb, operation] }
    end
  end

  delegate :resolve, to: :ContractConformance

  # Status → codes, as the description names them under each operation.
  def described_refusals
    operations.flat_map do |_, _, operation|
      operation.fetch('responses').filter_map do |status, response|
        codes = refusal_codes_of(response)
        [status.to_i, codes] if codes
      end
    end
  end

  def refusal_codes_of(response) = refusal_codes(resolve(response).dig('content', 'application/json', 'schema'))

  def refusal_codes(schema)
    schema = resolve(schema)
    return if schema.nil? || schema['allOf'].nil?

    code = schema['allOf'].filter_map { |part| part.dig('properties', 'code') }.sole
    code['enum'] || [code.fetch('const')]
  end

  # Every key and every value of the document, walked whole.
  def names(node)
    case node
    when Hash then node.flat_map { |key, value| [key, *names(value)] }
    when Array then node.flat_map { |value| names(value) }
    else [node]
    end
  end

  def parameter_and_property_names
    operations.flat_map do |_, _, operation|
      parameters = operation.fetch('parameters', []).map { |parameter| resolve(parameter)['name'] }
      body = operation.dig('requestBody', 'content', 'application/json', 'schema')
      parameters + (body ? resolve(body).fetch('properties').keys : [])
    end
  end

  # CA1.
  it 'is a valid OpenAPI 3.1 document' do
    expect(schemer.validate.map { it.fetch('error') }).to be_empty
    expect(document['openapi']).to start_with('3.1.')
  end

  it 'describes the six routes of the contract' do
    expect(document.fetch('paths').keys).to contain_exactly(
      '/api/v1/resolution', '/api/v1/demandes', '/api/v1/demandes/{echange}',
      '/api/v1/demandes/{echange}/document', '/api/v1/demandes/{echange}/previsualisation', '/auth/cles_publiques',
    )
  end

  # RG3, CA3: the description is the one description of the contract.
  it 'describes every route drawn under /api/v1, but the one serving it' do
    drawn = Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s.delete_suffix('(.:format)')
      next unless path.start_with?('/api/v1/') && path != '/api/v1/openapi.json'

      "#{route.verb} #{path.gsub(/:(\w+)/, '{}')}"
    end
    described = operations.map { |path, verb, _| "#{verb.upcase} #{path.gsub(/\{\w+\}/, '{}')}" }

    expect(drawn - described).to be_empty, "routes absentes de docs/openapi.yml : #{(drawn - described).join(', ')}"
  end

  describe 'the refusals' do
    let(:refusals) { RendersContractRefusals::REFUSALS.transform_keys(&:to_s) }

    # RG2: only the parameter `specification` makes these two answered, and
    # `evidence_type_unchosen` is the failure of a chain no route of the
    # contract runs.
    let(:undescribed) { %w[specification_invalid unannounced_specification evidence_type_unchosen] }

    it 'gives a refusal its two fields' do
      expect(document.dig('components', 'schemas', 'Refus')).to include(
        'required' => contain_exactly('code', 'erreur'), 'additionalProperties' => false,
      )
    end

    it 'names each code under the status the code table binds it to' do
      bound = refusals.transform_values { |status| Rack::Utils.status_code(status) }

      described_refusals.each do |status, codes|
        codes.each { |code| expect(bound[code]).to eq(status), "#{code} décrit sous #{status}, rendu sous #{bound[code].inspect}" }
      end
    end

    it 'names every code the contract may answer under one route at least' do
      described = described_refusals.flat_map(&:last)

      expect(refusals.keys - undescribed - described).to be_empty
      expect(described & undescribed).to be_empty
    end

    # CA2.
    it 'names what POST /api/v1/demandes refuses under 401 and 403' do
      responses = document.dig('paths', '/api/v1/demandes', 'post', 'responses')

      expect(refusal_codes_of(responses['401'])).to eq(%w[invalid_token])
      expect(refusal_codes_of(responses['403'])).to contain_exactly('unknown_requester', 'procedure_not_registered')
    end
  end

  describe 'the tokens' do
    # RG5, CA5.
    it 'requires of the beneficiary token the claims BeneficiaryToken and the beneficiary require' do
      expect(schemas.dig('JetonBeneficiaire', 'required'))
        .to match_array(BeneficiaryToken::REQUIRED_CLAIMS + %w[niveauGarantie nomUsage prenom dateNaissance])
      expect(schemas.dig('JetonBeneficiaire', 'properties').keys)
        .to include('identifiantEidas', 'lieuNaissance', 'sexe', 'reference')
    end

    # RG6, CA6.
    it 'requires of the call token the claims CallToken requires, and gives it no jti' do
      expect(schemas.dig('JetonAppel', 'required')).to match_array(CallToken::REQUIRED_CLAIMS)
      expect(schemas.dig('JetonAppel', 'properties').keys).to include('echange')
      expect(schemas.dig('JetonAppel', 'properties').keys).not_to include('jti')
    end

    it 'has each route of the contract ask for its own token' do
      securities = operations.to_h { |path, verb, operation| ["#{verb.upcase} #{path}", operation['security']] }

      expect(securities).to include(
        'POST /api/v1/demandes' => [{ 'jetonBeneficiaire' => [] }],
        'POST /api/v1/demandes/{echange}/previsualisation' => [{ 'jetonBeneficiaire' => [] }],
        'GET /api/v1/demandes/{echange}' => [{ 'jetonAppel' => [] }],
        'GET /api/v1/demandes/{echange}/document' => [{ 'jetonAppel' => [] }],
        'GET /api/v1/resolution' => [],
      )
    end
  end

  # RG4, CA4.
  describe 'the delivery' do
    let(:delivery) { document.dig('webhooks', 'remise', 'post') }
    let(:charge) { schemer.schema('ChargeOotsSignature') }

    def signed_payload(exchange)
      JWT.decode(DeliverySignature.new.call('%PDF', exchange), nil, false).first
    end

    it 'is a webhook carrying the two identifiers and the signature header' do
      expect(delivery['parameters'].map { [it['name'], it['in']] })
        .to contain_exactly(%w[echange query], %w[conversation query], %w[Oots-Signature header])
      expect(delivery.dig('requestBody', 'content').keys).to match_array(OotsMediaType::CODES)
    end

    it 'describes the payload DeliverySignature signs, with and without a reference' do
      expect(charge.validate(signed_payload(build(:exchange, reference: 'DOSSIER-42'))).to_a).to be_empty
      expect(charge.validate(signed_payload(build(:exchange, reference: nil))).to_a).to be_empty
    end
  end

  describe 'the enumerations' do
    it 'holds the formats, the statuses and the outcomes the code knows' do
      expect(schemas.dig('Demande', 'properties', 'format', 'enum')).to match_array(OotsMediaType::CODES)
      expect(schemas.dig('EtatEchange', 'properties', 'statut', 'enum')).to match_array(Exchange::STATUSES)
      # OOTS-395 RG14: the status of a line the demonstration asks for is not
      # described, as the parameter that leads to it is not.
      expect(schemas.dig('TypeResolu', 'properties', 'statut', 'enum'))
        .to match_array((ResolutionAnswer::STATUSES - %i[unannounced_specification]).map(&:to_s))
    end
  end

  # RG7, CA7.
  it 'describes neither specification nor exigenceHorsDemarche, and describes the rest' do
    expect(names(document)).not_to include('specification', 'exigenceHorsDemarche')
    expect(parameter_and_property_names)
      .to include('idExigence', 'idTypeJustificatif', 'classificationFournisseur', 'format', 'idConversation', 'previsualisation')
  end

  # CA11: what holds the answers of the request specs to the description.
  describe 'the conformance check' do
    let(:state) { { 'echange' => SecureRandom.uuid, 'conversation' => SecureRandom.uuid, 'statut' => 'sent' } }
    let(:failing) { raise_error(RSpec::Expectations::ExpectationNotMetError) }

    def check(body, status: 200, query: '')
      request = instance_double(ActionDispatch::Request, path: "/api/v1/demandes/#{state['echange']}", request_method: 'GET',
        query_string: query, raw_post: '', content_mime_type: nil, query_parameters: Rack::Utils.parse_query(query))
      response = instance_double(ActionDispatch::TestResponse, status:, body: body.to_json, media_type: 'application/json')

      ContractConformance.check!(request, response)
    end

    it 'lets a conforming answer through' do
      expect { check(state) }.not_to raise_error
    end

    it 'fails on a field the answer lacks, naming it' do
      expect { check(state.except('statut')) }.to raise_error(RSpec::Expectations::ExpectationNotMetError, /statut/)
    end

    it 'fails on a field the description does not carry' do
      expect { check(state.merge('etat' => 'sent')) }.to failing
    end

    it 'fails on a status the operation does not describe' do
      expect { check(state, status: 418) }.to failing
    end

    it 'fails on a refusal code the status does not name' do
      expect { check({ code: 'unknown_country', erreur: 'x' }, status: 404) }.to failing
    end

    it 'judges the answer to a request carrying another field the operation does not describe' do
      expect { check(state.except('statut'), query: 'pays=FR') }.to failing
    end

    it 'judges nothing of a request carrying a parameter only the demonstration procedure sends' do
      expect { check(state.except('statut'), query: 'specification=oots-edm:v2.0') }.not_to raise_error
    end
  end
end
