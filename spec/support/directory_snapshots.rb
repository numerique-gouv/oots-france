# A copy of the directories built on the captured answers of
# `spec/fixtures/common_services/`, keyed as the production sweep keys them.
#
# Two requirements: the test requirement, published by Austria, Greece and
# Finland and declared `NoMatch` by France; and a second one the Evidence Broker
# refuses with `EB:ERR:0001`. The copy is not checked against any signature, so
# the Evidence Broker answer gathering four countries is built here from the
# four captures, which each carry one.
#
# The captures are those of the acceptance's smoke-test requirements, which the
# public page hides by their identifiers — the nil and the max UUID: those are
# moved to ordinary ones. `smoke_tests: true` keeps them as captured.
#
# `italy: true` has Italy run its own production instance, answering under
# `oots-cs:v1.2` alone: it gives the test requirement under its own identifier,
# with a type of its own, and a requirement nobody else publishes; the
# deployment's instance holds, for Italy, a list carrying another type, which
# chapter 3.4 §2 forbids showing.
module DirectorySnapshots
  LIST = %r{<sdg:EvidenceTypeList>.*?</sdg:EvidenceTypeList>}m

  REQUIREMENT = 'https://sr.acc.oots.tech.ec.europa.eu/requirements/5c1d7e2a-3b4f-4a8e-9d6c-1e2f3a4b5c6d'.freeze
  EMPTY_REQUIREMENT = 'https://sr.acc.oots.tech.ec.europa.eu/requirements/8e7f6a5b-4c3d-4e2f-8a1b-9c8d7e6f5a4b'.freeze
  DISGUISED = {
    '00000000-0000-0000-0000-000000000000' => REQUIREMENT.split('/').last,
    'ffffffff-ffff-ffff-ffff-ffffffffffff' => EMPTY_REQUIREMENT.split('/').last,
  }.freeze

  # What the Data Service Directory answered for each evidence type, by the
  # first segment of its UUID: services for Austria and the simple Greek type, a
  # question about the user for the Projectathon one, nothing for Finland.
  DATA_SERVICES = {
    'cb10c17a' => 'dsd_data_services_at_cb10c17a',
    '198ab7cc' => 'dsd_data_services_at_198ab7cc',
    '8b0aeabd' => 'dsd_data_services_el_8b0aeabd',
    '8b3b6a31' => 'dsd_classification_requise_el_8b3b6a31',
    '19f0783e' => 'dsd_aucun_service_fr',
  }.freeze

  ITALY = 'https://servizisdg.gov.it'.freeze
  ITALIAN_SEARCH = %r{\A#{Regexp.escape(ITALY)}/(eb|dsd)/rest/search}
  ITALIAN_CERTIFICATES = 'config/certificats/services_communs_it_prod.pem'.freeze

  ITALIAN_REQUIREMENT = "https://sr.oots.tech.ec.europa.eu/requirements/#{REQUIREMENT.split('/').last}".freeze
  ITALIAN_ONLY_REQUIREMENT = 'https://sr.oots.tech.ec.europa.eu/requirements/005a80c1-f2d5-3cdb-bc65-2a085600fbde'.freeze
  ITALIAN_TYPE = 'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/IT/f569b1dc-fdfa-4b43-ae98-b9b90fafa2e3'.freeze
  ITALIAN_ONLY_TYPE = 'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/IT/d161d464-8adc-11ee-b9d1-0242ac120002'.freeze
  # The type the deployment's instance holds for Italy.
  HOME_ITALIAN_TYPE = 'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/IT/0a1b2c3d-0000-4000-8000-000000000000'.freeze

  # `italian` is what Italy's instance answered, `absences` the countries the
  # copy was taken without.
  def take_snapshot(taken_at: Time.zone.local(2026, 11, 8, 2, 43), data_services: {}, smoke_tests: false, italy: false,
                    italian: italian_answers, absences: {})
    answers = snapshot_answers(data_services:, smoke_tests:, italy:).transform_values { recorded(it) }
    answers.merge!(italian.transform_values { recorded(it, CommonServicesSpecification::FALLBACK) }) if italy
    result = Directories::ProductionSweep::Result.new(answers:, own_instances: italy ? %w[IT] : [], absences:)

    DirectorySnapshot.record!(result, taken_at:)
  end

  def recorded(body, specification = CommonServicesSpecification::IDENTIFIER)
    Directories::AnswerRecorder::Recorded.new(body:, specification:)
  end

  def snapshot_answers(data_services: {}, smoke_tests: false, italy: false)
    shown = smoke_tests ? :itself.to_proc : method(:disguised)
    evidence_types = shown.call(evidence_types_of_four_countries(italy:))

    evidence_broker_answers(shown, evidence_types, smoke_tests)
      .merge(data_service_answers(evidence_types, DATA_SERVICES.merge(data_services)))
  end

  def evidence_broker_answers(shown, evidence_types, smoke_tests)
    requirement, empty_requirement = smoke_tests ? DISGUISED.keys.map { "#{REQUIREMENT[%r{.*/}]}#{it}" } : [REQUIREMENT, EMPTY_REQUIREMENT]

    {
      snapshot_key({ queryId: EvidenceBrokerClient::REQUIREMENTS_QUERY }) =>
        shown.call(common_services_answer('eb_requirements_deux_fr').first),
      evidence_types_key(requirement) => evidence_types,
      evidence_types_key(empty_requirement) => common_services_answer('eb_requirements_vides').first,
    }
  end

  PRODUCTION = 'https://query.cs.oots.tech.ec.europa.eu'.freeze

  PRODUCTION_SEARCH = %r{\A#{Regexp.escape(PRODUCTION)}/(eb|dsd)/rest/search}

  # The countries of the code list the sweep tries for an instance of their own.
  SWEPT_COUNTRIES = %w[AT EL FI FR IT].freeze

  # The production directories, found through their NAPTR records and answering
  # what `answers` holds for each question — so that a sweep reading them all
  # records exactly that copy. The signature is doubled: the captures are signed
  # by the acceptance instances, which the production trust stores refuse.
  # Answers the resolver, which a spec asks what names it was given.
  #
  # With `italian`, Italy's own instance answers those, refusing
  # `oots-cs:v2.0` as it does; `failing` names records the resolver raises on.
  def serve_production_directories(answers = snapshot_answers, italian: nil, failing: {})
    stub_code_list(countries: SWEPT_COUNTRIES.index_with { it }, country_names: SWEPT_COUNTRIES.index_with { it })
    resolver = stub_production_resolution(italy: !italian.nil?, failing:)
    trust_every_production_answer
    stub_request(:get, PRODUCTION_SEARCH).to_return { |request| { body: answers.fetch(asked_key(request)) } }
    serve_italy(italian) if italian

    resolver
  end

  def trust_every_production_answer
    production = CommonServicesInstance::COMMISSION_CERTIFICATES.fetch(CommonServicesInstance::PRODUCTION)
    { production => CommonServicesInstance::COMMISSION_SIGNER_UNIT,
      ITALIAN_CERTIFICATES => nil }.each do |store, signer_unit|
      allow(CommonServicesSignature).to receive(:new).with(trust_store_path: Rails.root.join(store).to_s, signer_unit:)
        .and_return(instance_double(CommonServicesSignature, verify!: true))
    end
  end

  def serve_italy(answers)
    stub_request(:get, ITALIAN_SEARCH).to_return do |request|
      next { body: answers.fetch(asked_key(request)) } if request.headers['Accept-Version'] == CommonServicesSpecification::FALLBACK

      refusal = request.uri.path.start_with?('/eb/') ? 'eb_refus_version_it_prod' : 'dsd_refus_version_it'
      { status: 400, body: common_services_answer(refusal).first }
    end
  end

  def asked_key(request) = snapshot_key(WebMock::Util::QueryMapper.query_to_values(request.uri.query))

  def stub_production_resolution(italy: false, failing: {})
    resolver = instance_double(Resolv::DNS)
    allow(Resolv::DNS).to receive(:open).and_yield(resolver)
    allow(resolver).to receive(:getresources) do |name, _type|
      raise failing.fetch(name) if failing.key?(name)

      service = name[/\A\w+\.(\w+)\./, 1]
      host = italy && name.start_with?('it.') ? ITALY : PRODUCTION
      [Resolv::DNS::Resource::IN::NAPTR.new(100, 10, 'U', '', "!.*!#{host}/#{service}/!",
        Resolv::DNS::Name.create('.'))]
    end

    resolver
  end

  # What Italy's own instance answers, under `oots-cs:v1.2`: its requirements,
  # its list for each, and its Data Service Directory for each of its types.
  def italian_answers
    {
      snapshot_key({ queryId: EvidenceBrokerClient::REQUIREMENTS_QUERY, 'country-code': 'IT' }) => italian_requirements,
      evidence_types_key(ITALIAN_REQUIREMENT, country: 'IT') =>
        common_services_answer('eb_evidence_types_it_prod_v12').first.sub('00000000-0000-0000-0000-000000000000', REQUIREMENT.split('/').last),
      evidence_types_key(ITALIAN_ONLY_REQUIREMENT, country: 'IT') => common_services_answer('eb_evidence_types_it_005a80c1_v12').first,
      data_services_key(ITALIAN_TYPE, 'IT') => common_services_answer('dsd_data_services_it_v12').first,
      data_services_key(ITALIAN_ONLY_TYPE, 'IT') => common_services_answer('dsd_data_services_it_v12').first,
    }
  end

  # The test requirement under Italy's identifier, and one requirement Italy
  # alone publishes, both declared by Italy.
  def italian_requirements
    common_services_answer('eb_requirements_deux_fr').first
      .sub('oots-cs:v2.0', CommonServicesSpecification::FALLBACK)
      .sub('https://sr.acc.oots.tech.ec.europa.eu/requirements/ffffffff-ffff-ffff-ffff-ffffffffffff', ITALIAN_ONLY_REQUIREMENT)
      .sub('(TEST) Test Requirement 2', 'Proof of birth of child')
      .sub('https://sr.acc.oots.tech.ec.europa.eu/requirements/00000000-0000-0000-0000-000000000000', ITALIAN_REQUIREMENT)
      .gsub('<sdg:AdminUnitLevel1>FR<', '<sdg:AdminUnitLevel1>IT<')
  end

  def italian_only_uuid = ITALIAN_ONLY_REQUIREMENT.split('/').last

  # The captured refusal, its code changed: no capture holds a `DSD:ERR:0002`.
  def unknown_evidence_type_answer
    common_services_answer('dsd_aucun_service_fr').first.sub('DSD:ERR:0001', 'DSD:ERR:0002')
  end

  private

  def disguised(body)
    DISGUISED.reduce(body) { |found, (captured, moved)| found.gsub(captured, moved) }
  end

  def snapshot_key(parameters) = DirectorySnapshot::Answer.key(parameters)

  def evidence_types_key(requirement, country: nil)
    snapshot_key({ queryId: EvidenceBrokerClient::EVIDENCE_TYPES_QUERY, 'requirement-id': requirement,
                   'country-code': country }.compact)
  end

  # Italy's types are asked of its own instance, and the type the
  # deployment's instance holds for it of none.
  def data_service_answers(evidence_types, fixtures)
    home_pairs(evidence_types).to_h { |type, country| [data_services_key(type, country), fixture_body(fixtures.fetch(type.split('/').last[0, 8]))] }
  end

  def home_pairs(evidence_types)
    EvidenceTypesResponseParser.new(evidence_types).evidence_type_lists
      .reject { |list| list.country == 'IT' }
      .flat_map { |list| list.evidence_types.map { |type| [type.id, list.country] } }.uniq
  end

  # A capture's name, or a body built beside the captures.
  def fixture_body(answer) = answer.start_with?('<') ? answer : common_services_answer(answer).first

  def data_services_key(type, country)
    parameters = { queryId: DataServiceDirectoryClient::DATA_SERVICES_QUERY,
                   'evidence-type-classification': type, 'country-code': country }

    snapshot_key(parameters)
  end

  def evidence_types_of_four_countries(italy: false)
    austria = common_services_answer('eb_evidence_types_at').first
    others = [common_services_answer('eb_evidence_types_el').first, common_services_answer('eb_evidence_types_fi').first,
              evidence_types_declaring_no_match(reason: 'No such evidence in France')]
    others << home_list_for_italy if italy
    last_list = austria.scan(LIST).last

    austria.sub(last_list) { last_list + others.flat_map { |body| body.scan(LIST) }.join }
  end

  # Finland's list, moved to Italy under another type.
  def home_list_for_italy
    common_services_answer('eb_evidence_types_fi').first.scan(LIST).first
      .sub('<sdg:AdminUnitLevel1>FI<', '<sdg:AdminUnitLevel1>IT<')
      .sub(%r{https://[^<]*/19f0783e-[^<]*}, HOME_ITALIAN_TYPE)
  end
end
