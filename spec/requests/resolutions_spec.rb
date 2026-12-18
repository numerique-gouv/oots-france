require 'rails_helper'

RSpec.describe 'GET /api/v1/resolution' do
  let(:sr) { 'https://sr.oots.tech.ec.europa.eu' }
  let(:diploma) { build(:requirement, id: "#{sr}/requirements/11111111-1111-1111-1111-111111111111", descriptions: { 'EN' => 'Proof of diploma', 'FR' => 'Preuve de diplôme' }) }
  let(:enrolment) { build(:requirement, id: "#{sr}/requirements/22222222-2222-2222-2222-222222222222") }

  let(:requestable) { evidence_type('aaaaaaaa', 'Bachelorzeugnis') }
  let(:asking) { evidence_type('bbbbbbbb', 'Abschlusszeugnis') }
  let(:outdated) { evidence_type('cccccccc', 'Alter Nachweis') }
  let(:unpublished) { evidence_type('dddddddd', 'Kein Anbieter') }
  let(:failing) { evidence_type('eeeeeeee', 'Ausfall') }

  let(:provider) { build(:evidence_provider, descriptions: { 'DE' => 'Universität Heidelberg' }) }
  let(:service) { data_service(provider) }
  let(:outdated_service) do
    data_service(build(:evidence_provider, descriptions: { 'DE' => 'Altes Amt' }, access_point: build(:access_point, :outdated)))
  end
  let(:question) { build(:evidence_provider_classification) }
  let(:free_question) do
    build(:evidence_provider_classification, id: '2a3b4c5d-0000-4000-8000-000000000000',
      type: 'string', scheme_id: nil, value_expression: nil, descriptions: { 'EN' => 'Your student number' })
  end

  let(:broker) do
    instance_double(EvidenceBrokerClient, requirements: [diploma, enrolment]).tap do |broker|
      allow(broker).to receive(:evidence_type_lists) do |requirement_id:, **|
        raise CommonServicesError.new('vide', code: 'EB:ERR:0001') if requirement_id == enrolment.id

        [list('10', [requestable, asking]), list('20', [outdated]), list('30', [unpublished, failing])]
      end
    end
  end
  let(:dsd) do
    instance_double(DataServiceDirectoryClient).tap do |dsd|
      allow(dsd).to receive(:data_services) do |evidence_type_classification:, classifications:, **|
        directory_answer(evidence_type_classification, classifications)
      end
    end
  end
  let(:values) { instance_double(ClassificationValuesClient, values: [['Test case one', 'TC1']]) }
  let(:code_list) { Rails.root.join('spec/fixtures/common_services/classification_list_el_projectathon.gc').read }

  before do
    allow(Settings).to receive(:evidence_request_enabled?).and_return(true)
    allow(Directories::CommonServices).to receive(:new)
      .and_return(Directories::CommonServices.new(evidence_broker: broker, data_service_directory: dsd))
    allow(ClassificationValuesClient).to receive(:new).and_return(values)
  end

  it 'renders every requirement of the procedure, each with the combinations the country publishes' do
    resolve

    expect(response).to have_http_status(:ok)
    expect(body).to include('procedureCode' => '00', 'countryCode' => 'DE')
    expect(body['requirements'].pluck('id')).to eq([diploma.id, enrolment.id])
    expect(body['requirements'].first['descriptions']).to eq('EN' => 'Proof of diploma', 'FR' => 'Preuve de diplôme')
    expect(body['requirements'].first['evidenceTypeLists'].pluck('id')).to eq(%w[10 20 30])
  end

  it 'reads the broker for the procedure in our jurisdiction, and for each requirement in the country' do
    resolve

    expect(broker).to have_received(:requirements).with(procedure_code: '00', country_code: 'FR')
    expect(broker).to have_received(:evidence_type_lists).with(requirement_id: enrolment.id, country_code: 'DE')
  end

  it 'leaves a requirement the country publishes nothing for without combination' do
    resolve

    expect(body['requirements'].last['evidenceTypeLists']).to eq([])
  end

  it 'names the provider of a requestable type, in its language, with the formats its service publishes' do
    resolve

    expect(type_entry(requestable)).to eq(
      'id' => requestable.id, 'label' => 'Bachelorzeugnis', 'language' => 'DE', 'status' => 'requestable',
      'provider' => { 'name' => 'Universität Heidelberg', 'language' => 'DE' },
      'formats' => ['application/pdf', 'application/json'],
    )
  end

  it 'names a provider whose access point speaks no line of ours, with the lines it announces' do
    resolve

    expect(type_entry(outdated)).to include(
      'status' => 'line_not_spoken', 'provider' => { 'name' => 'Altes Amt', 'language' => 'DE' },
      'announcedLines' => ['oots-edm:v1.0'],
    )
  end

  it 'renders the questions of a DSD:ERR:0005, the values of a code list read in clear' do
    resolve

    expect(type_entry(asking)).to include('status' => 'classification_required')
    expect(type_entry(asking)['questions']).to eq([
      { 'id' => question.id, 'descriptions' => question.descriptions, 'type' => 'codelist',
        'values' => [{ 'code' => 'TC1', 'label' => 'Test case one' }] },
      { 'id' => free_question.id, 'descriptions' => free_question.descriptions, 'type' => 'string' },
    ])
    expect(values).to have_received(:values).with(question.value_expression, scheme: question.scheme_id, language: 'EN')
  end

  it 'renders a code list it could not read as no values, the question still asked' do
    allow(values).to receive(:values).and_return(nil)

    resolve

    expect(type_entry(asking)['questions'].first['values']).to be_nil
  end

  # Open without a token: the address a directory gives is not followed to an
  # internal host.
  it 'reads no code list on an internal host, the question still asked' do
    allow(ClassificationValuesClient).to receive(:new).and_call_original
    allow(PublicHost).to receive(:addresses).and_return(['10.0.0.5'])

    resolve

    expect(response).to have_http_status(:ok)
    expect(type_entry(asking)['questions'].first).to include('type' => 'codelist', 'values' => nil)
    expect(a_request(:get, /oots\.tech\.ec\.europa\.eu/)).not_to have_been_made
  end

  it 'reads no code list whose reading lasts past the timeout, the question still asked' do
    allow(ClassificationValuesClient).to receive(:new).and_wrap_original do |original|
      original.call.tap { allow(it).to receive(:monotonic).and_return(0.0, 5.0, 11.0) }
    end
    allow(PublicHost).to receive(:addresses).and_return(['93.184.216.34'])
    stub_request(:get, question.value_expression).to_return(body: code_list)
    stub_request(:get, "#{question.scheme_id}?redirect=yes").to_return(status: 404)

    resolve

    expect(response).to have_http_status(:ok)
    expect(type_entry(asking)['questions'].first).to include('type' => 'codelist', 'values' => nil)
  end

  # Chapter 3.1.4 §4.4.3.3: « via the SR with all values included using the
  # schemeID […] and adding "?redirect=yes" as postfix ».
  describe 'a code list read at the Semantic Repository, the first unreadable' do
    let(:file) { 'https://code.europa.eu/oots/tdd/ms_assets/-/raw/acceptance_sr/ms_classifications/EL/ProjectathonTestCases/1.0.gc' }

    before do
      allow(ClassificationValuesClient).to receive(:new).and_call_original
      allow(PublicHost).to receive(:addresses).and_return(['93.184.216.34'])
      stub_request(:get, question.value_expression).to_return(status: 404)
      stub_request(:get, "#{question.scheme_id}?redirect=yes")
        .to_return(status: 302, headers: { 'Location' => file.sub('/-/raw/', '/blob/') })
    end

    it 'renders the values of the whole list of the Member State' do
      stub_request(:get, file).to_return(body: code_list)

      resolve

      expect(type_entry(asking)['questions'].first['values'].first)
        .to eq('code' => 'TC03', 'label' => 'TC03 - Evidence request error flow due to Basic Registry error')
    end

    it 'renders no values where that list cannot be read either' do
      stub_request(:get, file).to_return(status: 404)

      resolve

      expect(type_entry(asking)['questions'].first).to include('type' => 'codelist', 'values' => nil)
    end
  end

  it 'names the provider once the questions are answered, asking the directory with the answers' do
    resolve(providerClassification: { asking.id => { question.id => 'TC1', free_question.id => '42' } })

    expect(type_entry(asking)).to include('status' => 'requestable', 'provider' => { 'name' => 'Universität Heidelberg', 'language' => 'DE' })
    expect(dsd).to have_received(:data_services)
      .with(evidence_type_classification: asking.id, country_code: 'DE', classifications: { question.id => 'TC1', free_question.id => '42' })
    expect(dsd).to have_received(:data_services)
      .with(evidence_type_classification: requestable.id, country_code: 'DE', classifications: {})
  end

  it 'says nobody provides a type the directory publishes no provider for' do
    resolve

    expect(type_entry(unpublished)).to eq(
      'id' => unpublished.id, 'label' => 'Kein Anbieter', 'language' => 'DE', 'status' => 'no_provider',
    )
  end

  it 'keeps the other types standing when the directory fails on one' do
    resolve

    expect(type_entry(failing)).to include('status' => 'directory_unanswered')
    expect(type_entry(requestable)).to include('status' => 'requestable')
  end

  it 'answers a malformed question as a directory without usable answer' do
    allow(question).to receive(:valid?).and_return(false)

    resolve

    expect(type_entry(asking)).to include('status' => 'directory_unanswered')
    expect(type_entry(asking)).not_to have_key('questions')
  end

  it 'answers a DSD:ERR:0005 asking no question as a directory without usable answer' do
    allow(question).to receive(:valid?).and_return(true)
    allow(dsd).to receive(:data_services).and_raise(CommonServicesError.new('précision', code: 'DSD:ERR:0005'))

    resolve

    expect(type_entry(asking)).to include('status' => 'directory_unanswered')
  end

  it 'reads a country code written in lower case as the country' do
    resolve(countryCode: 'de')

    expect(body['countryCode']).to eq('DE')
    expect(broker).to have_received(:evidence_type_lists).with(requirement_id: diploma.id, country_code: 'DE')
  end

  it 'asks the directory once for a type two requirements share' do
    allow(broker).to receive(:evidence_type_lists).and_return([list('10', [requestable])])

    resolve

    expect(dsd).to have_received(:data_services).once
  end

  it 'renders only the requirement requirementId names' do
    resolve(requirementId: enrolment.id)

    expect(body['requirements'].pluck('id')).to eq([enrolment.id])
    expect(body['requirements'].first['evidenceTypeLists']).to eq([])
  end

  # The two parameters the demonstration's cards set, which
  # `docs/openapi.yml` does not describe.
  describe 'for the demonstration' do
    let(:current) { evidence_type('ffffffff', 'Neuer Nachweis') }
    let(:legacy_service) do
      data_service(build(:evidence_provider, descriptions: { 'DE' => 'Altes Amt' }, access_point: build(:access_point, :legacy_line)))
    end

    before do
      allow(broker).to receive(:evidence_type_lists).and_return([list('10', [requestable]), list('20', [current])])
      allow(dsd).to receive(:data_services) do |evidence_type_classification:, **|
        evidence_type_classification == current.id ? [legacy_service] : [service]
      end
    end

    it 'names without offering a type whose provider does not announce the line asked for' do
      resolve(specification: 'oots-edm:v2.0')

      expect(type_entry(current)).to include('status' => 'unannounced_specification',
        'provider' => { 'name' => 'Altes Amt', 'language' => 'DE' }, 'announcedLines' => ['oots-edm:v1.2'])
    end

    it 'offers the same type when the line asked for is the one it announces' do
      resolve(specification: 'oots-edm:v1.2')

      expect(type_entry(current)).to include('status' => 'requestable')
    end

    it 'resolves a requirement the procedure does not carry, read without a country' do
      outside = build(:requirement, id: "#{sr}/requirements/99999999-9999-9999-9999-999999999999",
        descriptions: { 'EN' => '(TEST) Test Requirement' })
      allow(broker).to receive(:requirement_evidence)
        .and_return(instance_double(EvidenceTypesResponseParser, requirement: outside))

      resolve(requirementId: outside.id, requirementOutsideProcedure: 'true')

      expect(response).to have_http_status(:ok)
      expect(body['requirements'].pluck('id', 'descriptions')).to eq([[outside.id, { 'EN' => '(TEST) Test Requirement' }]])
      expect(broker).not_to have_received(:requirements)
    end
  end

  it 'asks for no token, opens no exchange and journals nothing' do
    expect { resolve }.not_to(change { [Exchange.count, AuditEvent.count] })

    expect(response).to have_http_status(:ok)
  end

  describe 'its refusals' do
    it 'answers 501 when the querying is not enabled' do
      allow(Settings).to receive(:evidence_request_enabled?).and_return(false)

      resolve

      expect_refusal(:not_implemented, 'service_closed')
    end

    it 'refuses a request missing the procedure or the country' do
      get api_resolution_path, params: { countryCode: 'DE' }

      expect_refusal(:unprocessable_content, 'parameter_missing', /procedureCode/)
    end

    %i[procedureCode countryCode requirementId].each do |name|
      it "refuses #{name} repeated as a list, or nested as an object" do
        malformed_values = [%w[DE FR], { 'a' => 'b' }]
        malformed_values.each do |malformed|
          resolve(name => malformed)

          expect_refusal(:unprocessable_content, 'parameter_invalid', /#{name}/)
        end
      end
    end

    it 'refuses a specification France does not speak' do
      resolve(specification: 'oots-edm:v1.0')

      expect_refusal(:unprocessable_content, 'specification_invalid', /oots-edm:v2.0/)
    end

    it 'refuses a requirement outside the procedure the Evidence Broker does not know' do
      allow(broker).to receive(:requirement_evidence).and_raise(CommonServicesError.new('inconnue', code: 'EB:ERR:0002'))

      resolve(requirementId: "#{sr}/requirements/99999999-9999-9999-9999-999999999999", requirementOutsideProcedure: 'true')

      expect_refusal(:unprocessable_content, 'unknown_requirement')
    end

    it 'refuses requirementOutsideProcedure without the requirement it is about' do
      resolve(requirementOutsideProcedure: 'true')

      expect_refusal(:unprocessable_content, 'parameter_missing')
    end

    describe 'a procedure code outside the procedure' do
      let(:outside) { "#{sr}/requirements/99999999-9999-9999-9999-999999999999" }

      before do
        allow(broker).to receive(:requirement_evidence)
          .and_return(instance_double(EvidenceTypesResponseParser, requirement: build(:requirement, id: outside)))
      end

      it 'refuses one R-EDM-REQ-C003 does not admit, as the request does, before any directory' do
        resolve(procedureCode: 'ZZ9', requirementId: outside, requirementOutsideProcedure: 'true')

        expect_refusal(:unprocessable_content, 'unknown_procedure', 'Le code de démarche doit être un code de la liste Procedures, ou 00')
        expect(broker).not_to have_received(:requirements)
        expect(broker).not_to have_received(:requirement_evidence)
      end

      it 'does not refuse 00 nor a code of the Procedures list for it' do
        %w[00 T1].each do |code|
          resolve(procedureCode: code, requirementId: outside, requirementOutsideProcedure: 'true')

          expect(response).to have_http_status(:ok)
        end
      end
    end

    it 'refuses a country code no country carries, and journals nothing' do
      expect { resolve(countryCode: 'ZZ') }.not_to change(AuditEvent, :count)

      expect_refusal(:unprocessable_content, 'unknown_country', /ZZ/)
    end

    [
      'TC1',
      { asking: 'TC1' },
      { 'https://sr/type' => { '1254f10f-406e-4f28-b1ba-d107b93fa264' => %w[TC1] } },
      { 'https://sr/type' => { 'pas-un-uuid' => 'TC1' } },
      { 'https://sr/type' => { '1254f10f-406e-4f28-b1ba-d107b93fa264' => '' } },
    ].each do |malformed|
      it "refuses providerClassification shaped as #{malformed}" do
        resolve(providerClassification: malformed)

        expect_refusal(:unprocessable_content, 'provider_classification_invalid')
      end
    end

    it 'refuses a procedure the broker does not know' do
      allow(broker).to receive(:requirements).and_raise(CommonServicesError.new('vide', code: 'EB:ERR:0005'))

      resolve

      expect_refusal(:unprocessable_content, 'unknown_procedure')
    end

    it 'refuses a requirement the procedure does not carry' do
      resolve(requirementId: "#{sr}/requirements/99999999-9999-9999-9999-999999999999")

      expect_refusal(:unprocessable_content, 'unknown_requirement', /99999999/)
    end

    it 'refuses a requirement the broker says it does not know' do
      allow(broker).to receive(:evidence_type_lists).and_raise(CommonServicesError.new('inconnue', code: 'EB:ERR:0002'))

      resolve

      expect_refusal(:unprocessable_content, 'unknown_requirement')
    end

    it 'answers 502 on a published requirement this application cannot carry' do
      allow(broker).to receive(:requirements).and_return([build(:requirement, id: 'pas une exigence')])

      resolve

      expect_refusal(:bad_gateway, 'invalid_directory_entry')
    end

    it 'answers 502 when the broker cannot be reached for the combinations' do
      allow(broker).to receive(:evidence_type_lists).and_raise(CommonServicesError, 'annuaire injoignable')

      resolve

      expect_refusal(:bad_gateway, 'common_services_refused', /injoignable/)
    end

    it 'answers 502 when the broker cannot be reached' do
      allow(broker).to receive(:requirements).and_raise(CommonServicesError, 'annuaire injoignable')

      resolve

      expect_refusal(:bad_gateway, 'common_services_refused', /injoignable/)
    end
  end

  # The route asks for no token: past the limit, a client address is refused
  # before anything is read, the parameters included.
  describe 'its rate' do
    include ActiveSupport::Testing::TimeHelpers

    before do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      stub_const('CountsCalls::LIMIT', 2)
      2.times do
        resolve
        admitted << response.status
      end
    end

    let(:admitted) { [] }

    it 'answers the calls up to the limit' do
      expect(admitted).to eq([200, 200])
    end

    it 'answers 429 past the limit, with the delay to wait' do
      resolve

      expect_refusal(:too_many_requests, 'too_many_requests', /Retry-After/)
      expect(response.headers['Retry-After']).to eq('60')
    end

    it 'counts each client address on its own' do
      get api_resolution_path, params: { procedureCode: '00', countryCode: 'DE' }, headers: { 'X-Forwarded-For' => '203.0.113.7' }

      expect(response).to have_http_status(:ok)
    end

    it 'asks no directory once the limit is passed' do
      resolve

      expect(response).to have_http_status(:too_many_requests)
      expect(broker).to have_received(:requirements).twice
    end

    it 'refuses past the limit whatever the query string carries' do
      get '/api/v1/resolution?x=%FF'

      expect_refusal(:too_many_requests, 'too_many_requests')
    end

    it 'leaves the request card uncounted, the card counting each browser itself' do
      answer = RequesterContract.new.resolve(procedure_code: '00', country_code: 'DE')

      expect(answer.status).to eq(200)
    end

    it 'counts every call over HTTP, no header standing for the card' do
      get api_resolution_path, params: { procedureCode: '00', countryCode: 'DE' }, headers: { 'Oots-Card' => 'card' }

      expect_refusal(:too_many_requests, 'too_many_requests')
    end

    it 'leaves the token-bearing routes alone' do
      resolve
      post '/api/v1/evidence_requests'

      expect(response).to have_http_status(:unauthorized)
    end

    it 'counts again once the window has passed, however often it was called meanwhile' do
      travel(40.seconds) { resolve }
      travel(CountsCalls::WINDOW + 1.second) { resolve }

      expect(response).to have_http_status(:ok)
    end
  end

  # The provider named here is the one a request with the same parameters
  # addresses, in a format it accepts: both go through the same façade method.
  describe 'against the request' do
    it 'names the provider the request resolves, and formats it accepts' do
      answers = { question.id => 'TC1', free_question.id => '42' }
      resolve(providerClassification: { asking.id => answers })
      named = type_entry(asking)

      resolved = EvidenceRequest::ResolveProvider.call(
        evidence_type: asking, country_code: 'DE', provider_classification_answers: answers,
        requested_format: named['formats'].last, common_services: Directories::CommonServices.new(evidence_broker: broker, data_service_directory: dsd),
      )

      expect(resolved).to be_success
      expect(resolved.provider.label).to eq(named['provider']['name'])
      expect(resolved.data_service.distribution_format).to eq('application/json')
    end
  end

  def resolve(overrides = {})
    get api_resolution_path, params: { procedureCode: '00', countryCode: 'DE', **overrides }
  end

  def body = response.parsed_body

  def type_entry(type)
    body['requirements'].flat_map { |requirement| requirement['evidenceTypeLists'] }
      .flat_map { |combination| combination['types'] }.find { |entry| entry['id'] == type.id }
  end

  def expect_refusal(status, code, reason = anything)
    expect(response).to have_http_status(status)
    expect(body).to match('code' => code, 'error' => reason)
  end

  def evidence_type(prefix, title)
    build(:evidence_type, id: "#{sr}/evidencetypeclassifications/DE/#{prefix}-0000-4000-8000-000000000000", descriptions: { 'DE' => title })
  end

  def list(id, types) = build(:evidence_type_list, id:, country: 'DE', evidence_types: types)

  def data_service(provider)
    build(:data_service, providers: [provider],
      distributions: [Distribution.new(format: 'application/pdf'), Distribution.new(format: 'application/json')])
  end

  def directory_answer(type_id, classifications)
    case type_id
    when requestable.id then [service]
    when outdated.id then [outdated_service]
    when unpublished.id then raise CommonServicesError.new('aucun', code: 'DSD:ERR:0001')
    when failing.id then raise CommonServicesError, 'annuaire injoignable'
    when asking.id then answer_or_ask(classifications)
    end
  end

  def answer_or_ask(classifications)
    return [service] if classifications.present?

    raise CommonServicesError.new('précision', code: 'DSD:ERR:0005', classifications: [question, free_question])
  end
end
