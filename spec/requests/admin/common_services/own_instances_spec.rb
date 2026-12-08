require 'rails_helper'

# Italy runs its own instance of the Common Services, and its record resolves
# there; Austria's resolves to the Commission's, as the deployment's does. Read
# against what both instances really answered in acceptance: the Commission's
# 53 requirements, 21 of which still carry Italian declarations, and Italy's 59
# under 60 identifiers, the nil UUID among them under two hosts. The only
# requirement the two share is that one.
RSpec.describe 'Admin::CommonServices pages reading the instance a member state runs' do
  let(:italian_search) { "#{DirectoryStubs::ITALY}/eb/rest/search" }
  let(:nil_uuid) { '00000000-0000-0000-0000-000000000000' }
  let(:acceptance_nil) { "https://sr.acc.oots.tech.ec.europa.eu/requirements/#{nil_uuid}" }
  let(:production_nil) { "https://sr.oots.tech.ec.europa.eu/requirements/#{nil_uuid}" }
  let(:birth) { '005a80c1-f2d5-3cdb-bc65-2a085600fbde' }
  let(:italy) { DirectoryStubs::ITALY }

  before do
    sign_in
    stub_code_list(countries: { 'FR' => 'France (la)', 'IT' => 'Italie (l’)', 'AT' => 'Autriche (l’)' },
      country_names: { 'FR' => 'France', 'IT' => 'Italy', 'AT' => 'Austria' })
    stub_directory_resolution(own: { 'IT' => italy })
    stub_directory_body('eb', 'requirements-by-procedure', *common_services_answer('eb_requirements_catalogue'))
    stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fr')
    stub_italian('requirements-by-procedure', 'eb_requirements_it_v12')
    stub_italian('evidence-types-by-requirement', 'eb_aucun_type_it_v12')
    stub_italian('evidence-types-by-requirement', 'eb_evidence_types_it_v12', requirement: acceptance_nil)
    stub_italian('evidence-types-by-requirement', 'eb_evidence_types_it_prod_v12', requirement: production_nil)
    stub_italian('evidence-types-by-requirement', 'eb_evidence_types_it_005a80c1_v12',
      requirement: "https://sr.oots.tech.ec.europa.eu/requirements/#{birth}")
  end

  # Italy refuses `oots-cs:v2.0` and answers under `oots-cs:v1.2`, as it does.
  def stub_italian(query_fragment, fixture, requirement: nil)
    asked = { 'queryId' => a_string_including(query_fragment), 'country-code' => 'IT' }
    asked['requirement-id'] = requirement if requirement
    refusal, refusal_headers = common_services_answer('eb_refus_version_it')
    answer, headers = common_services_answer(fixture)

    stub_request(:get, italian_search).with(query: hash_including(asked), headers: { 'Accept-Version' => 'oots-cs:v2.0' })
      .to_return(status: 400, body: refusal, headers: refusal_headers)
    stub_request(:get, italian_search).with(query: hash_including(asked), headers: { 'Accept-Version' => 'oots-cs:v1.2' })
      .to_return(body: answer, headers:)
  end

  def stub_italian_outage = stub_request(:get, italian_search).with(query: hash_including({})).to_return(status: 504)

  # A listing served in two parts comes back as a fragment, with no `main`.
  def main = response.parsed_body.at_css('main') || response.parsed_body

  def alert = main.at_css('.fr-alert.fr-alert--warning')

  def italian_types_asked
    a_request(:get, italian_search)
      .with(query: hash_including('queryId' => a_string_including('evidence-types'), 'country-code' => 'IT'),
        headers: { 'Accept-Version' => 'oots-cs:v1.2' })
  end

  def listing(path) = get(path, params: { listing: 1 })

  describe 'the list of countries' do
    it 'asks Italy its own instance with its country, and Austria nothing' do
      get admin_common_services_countries_path

      expect(response).to have_http_status(:ok)
      expect(a_request(:get, italian_search).with(query: hash_including('country-code' => 'IT'))).to have_been_made.at_least_once
      expect(a_request(:get, %r{/eb/rest/search}).with(query: hash_including('country-code' => 'AT'))).not_to have_been_made
      expect(main.css('.fr-card__title').map(&:text).join).to include('Italie')
    end

    it 'shows the other countries and an alert naming Italy when its instance does not answer' do
      stub_italian_outage

      get admin_common_services_countries_path

      expect(response).to have_http_status(:ok)
      expect(main.css('.fr-card').size).to eq(26)
      expect(main.css('.fr-card__title').map(&:text).join).not_to include('Italie')
      expect(alert.text).to include("L'instance des Common Services de l'Italie n'a pas répondu", '504')
    end

    # The record is resolved on a thread of its own, which must say its error in
    # the reader's language.
    it 'says it in English to an English reader' do
      failing = -> { raise CommonServicesInstance::DnsFailure, I18n.t('clients.common_services_instance.dns_failure', name: 'it.eb', error: 'timeout') }
      stub_directory_resolution(own: { 'IT' => failing })

      get admin_common_services_countries_path(locale: 'en')
      follow_redirect!

      expect(alert.text).to include('DNS resolution failed for "it.eb"')
    end

    it 'says the same when the Italian record cannot be read' do
      stub_directory_resolution(own: { 'IT' => CommonServicesInstance::DnsFailure.new('it.eb.v1.cs.acc : délai') })

      get admin_common_services_countries_path

      expect(response).to have_http_status(:ok)
      expect(alert.text).to include("de l'Italie", 'délai')
    end
  end

  # Every page joining the countries says which instance it could not read.
  it 'names Italy in an alert on every page joining the countries, when its instance does not answer' do
    stub_italian_outage

    [admin_common_services_root_path, admin_common_services_procedures_path,
     admin_common_services_procedure_path('T1'), admin_common_services_requirement_path(nil_uuid),
     admin_common_services_requirement_procedures_path(nil_uuid)].each do |path|
      get path

      expect(response).to have_http_status(:ok), path
      expect(alert&.text).to include("de l'Italie"), path
    end
    listing admin_common_services_requirements_path
    expect(alert&.text).to include("de l'Italie")
  end

  describe 'a page about Italy as a requester' do
    it 'reads the procedures its own instance declares, and nothing the Commission still holds' do
      get admin_common_services_country_procedures_path('IT')

      expect(main.css('.fr-card').size).to eq(11)
      expect(main.at_css('.fr-accordion').text).to include(italy, 'country-code', 'IT', 'oots-cs:v1.2')
    end

    it 'lists under one procedure the requirements Italy declares there, from both ends' do
      [admin_common_services_country_procedure_path('IT', 'T1'),
       admin_common_services_procedure_country_path('T1', 'IT')].each do |path|
        get path

        expect(response).to have_http_status(:ok)
        expect(main.css('.fr-card').size).to eq(15)
        expect(response.body).not_to include('70061de0-cb4e-47d7-8593-28452d03b62e')
      end
    end

    it 'answers with the refusal page when its instance does not answer' do
      stub_italian_outage

      get admin_common_services_country_procedures_path('IT')

      expect(response).to have_http_status(:bad_gateway)
    end

    it 'answers the same when its record cannot be read' do
      stub_directory_resolution(own: { 'IT' => CommonServicesInstance::DnsFailure.new('it.eb.v1.cs.acc : délai') })

      get admin_common_services_country_procedures_path('IT')

      expect(response).to have_http_status(:bad_gateway)
    end

    it 'leaves the Commission as the only instance asked when an address is configured' do
      allow(Settings).to receive(:common_services_base_url).and_call_original
      allow(Settings).to receive(:common_services_base_url).with('eb').and_return("#{DirectoryStubs::ACCEPTANCE}/eb/")

      get admin_common_services_country_procedures_path('IT')

      expect(a_request(:get, %r{/eb/rest/search})).to have_been_made.once
      expect(a_request(:get, italian_search)).not_to have_been_made
      expect(CommonServicesInstance).not_to have_received(:new).with('eb', country: 'IT')
    end
  end

  describe 'a page about Italy as a provider' do
    it 'sweeps its own instance on the requirements it gives, and on no other' do
      listing admin_common_services_country_requirements_path('IT')

      expect(italian_types_asked).to have_been_made.times(60)
      expect(a_request(:get, %r{/eb/rest/search}).with(query: hash_including(
        'requirement-id' => 'https://sr.acc.oots.tech.ec.europa.eu/requirements/70061de0-cb4e-47d7-8593-28452d03b62e',
        'country-code' => 'IT',
      ))).not_to have_been_made
    end

    it 'shows what Italy publishes, a refusal for want of anything raising no alert' do
      listing admin_common_services_country_requirements_path('IT')

      expect(response).to have_http_status(:ok)
      expect(main.css('.fr-card').size).to eq(2)
      expect(response.body).to include('Proof of birth of child')
      expect(alert).to be_nil
      expect(main.at_css('.fr-accordion').text.squish).to include('chacune des 60 exigences du catalogue')
    end
  end

  it 'answers a country nobody tries with a 404, resolving nothing for it' do
    get admin_common_services_country_procedures_path('ZZ')

    expect(response).to have_http_status(:not_found)
    expect(CommonServicesInstance).not_to have_received(:new).with('eb', country: 'ZZ')
  end

  describe 'a page about Austria' do
    it 'names no country to the directory, as before' do
      listing admin_common_services_country_requirements_path('AT')
      get admin_common_services_requirement_country_path(nil_uuid, 'AT')

      # The captured answer carries French lists alone: nothing for Austria.
      expect(response).to have_http_status(:not_found)
      expect(a_request(:get, %r{/eb/rest/search}).with(query: hash_including('country-code' => 'AT'))).not_to have_been_made
    end
  end

  describe 'the list of requirements' do
    before { listing admin_common_services_requirements_path }

    def card(uuid) = main.at_css("a[href='#{admin_common_services_requirement_path(uuid)}']").ancestors('.fr-card').first

    it 'joins both instances, the nil UUID once whatever host each writes it under' do
      expect(main.css('.fr-card').size).to eq(111)
      expect(main.css("a[href='#{admin_common_services_requirement_path(nil_uuid)}']").size).to eq(1)
      expect(card(nil_uuid).text).to include('France', 'Italie')
    end

    it 'carries a requirement only Italy publishes, among Italy’s' do
      expect(card(birth).text).to include('Proof of birth of child', 'Italie')
    end
  end

  # Decided on 2026-12-01: Italy leaves the providers of every requirement, its
  # requirements stay listed.
  describe 'the list of requirements when the Italian instance fails during the sweep' do
    before do
      stub_request(:get, italian_search).with(query: hash_including('requirement-id' =>
        "https://sr.oots.tech.ec.europa.eu/requirements/#{birth}")).to_return(status: 504)
      listing admin_common_services_requirements_path
    end

    def card(uuid) = main.at_css("a[href='#{admin_common_services_requirement_path(uuid)}']").ancestors('.fr-card').first

    it 'names Italy, keeps its requirements, and counts it among the providers of none' do
      expect(alert.text).to include("de l'Italie")
      expect(card(birth).text).to include('Proof of birth of child')
      expect(card(birth).text).not_to include('Italie')
      expect(card(nil_uuid).text).not_to include('Italie')
      expect(main.css('.fr-accordion').map(&:text).join).not_to include(italy)
    end
  end

  describe 'the list of requirements, read whole' do
    before { listing admin_common_services_requirements_path }

    def card(uuid) = main.at_css("a[href='#{admin_common_services_requirement_path(uuid)}']").ancestors('.fr-card').first

    it 'carries a requirement only Italy publishes, among Italy’s, as a provider' do
      expect(card(birth).text).to include('Proof of birth of child', 'Italie')
    end

    it 'puts one block per instance in each query performed, and badges nothing' do
      accordions = main.css('.fr-accordion')

      expect(accordions.size).to eq(2)
      accordions.each do |accordion|
        expect(accordion.text).to include(DirectoryStubs::ACCEPTANCE, italy)
        expect(accordion.css('p').last.text.squish).to include('country-code = IT', 'Accept-Version = oots-cs:v1.2')
      end
      expect(main.css('.fr-badge').map(&:text).join).not_to include('Common Services')
    end
  end

  describe 'the pages of a requirement' do
    it 'asks Italy about the nil UUID under both identifiers it gives it, and shows both types' do
      get admin_common_services_requirement_country_path(nil_uuid, 'IT')

      expect(response).to have_http_status(:ok)
      expect(italian_types_asked.with(query: hash_including('requirement-id' => acceptance_nil))).to have_been_made
      expect(italian_types_asked.with(query: hash_including('requirement-id' => production_nil))).to have_been_made
      expect(response.body).to include(
        admin_common_services_requirement_evidence_type_providers_path(nil_uuid, 'e048a958-8adc-11ee-b9d1-0242ac120002'),
        admin_common_services_requirement_evidence_type_providers_path(nil_uuid, 'f569b1dc-fdfa-4b43-ae98-b9b90fafa2e3'),
      )
    end

    it 'answers every address of a requirement only Italy publishes' do
      [admin_common_services_requirement_path(birth), admin_common_services_requirement_procedures_path(birth),
       admin_common_services_requirement_country_path(birth, 'IT')].each do |path|
        get path

        expect(response).to have_http_status(:ok), path
      end
      expect(response.body).to include('d161d464-8adc-11ee-b9d1-0242ac120002')
    end

    it 'leads to the providers of an Italian type, asked of the Italian directory with its country' do
      dsd_search = "#{italy}/dsd/rest/search"
      refusal, refusal_headers = common_services_answer('dsd_refus_version_it')
      answer, headers = common_services_answer('dsd_data_services_it_v12')
      stub_request(:get, dsd_search).with(query: hash_including({}), headers: { 'Accept-Version' => 'oots-cs:v2.0' })
        .to_return(status: 400, body: refusal, headers: refusal_headers)
      stub_request(:get, dsd_search).with(query: hash_including({}), headers: { 'Accept-Version' => 'oots-cs:v1.2' })
        .to_return(body: answer, headers:)

      get admin_common_services_requirement_evidence_type_providers_path(birth, 'd161d464-8adc-11ee-b9d1-0242ac120002')

      expect(response).to have_http_status(:ok)
      expect(a_request(:get, dsd_search).with(query: hash_including('country-code' => 'IT'))).to have_been_made.at_least_once
    end

    context 'when the Italian instance does not answer' do
      before { stub_italian_outage }

      it 'shows a French type of a requirement both publish, with no alert' do
        french = EvidenceTypesResponseParser.new(common_services_answer('eb_evidence_types_fr').first)
          .evidence_type_lists.flat_map(&:evidence_types).first
        stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_aucun_service_fr')

        get admin_common_services_requirement_evidence_type_providers_path(nil_uuid, french.uuid)

        expect(response).to have_http_status(:ok)
        expect(main.css('.fr-alert').text).not_to include('504')
      end

      it 'answers a type found in no answer with the error of the Italian instance' do
        get admin_common_services_requirement_evidence_type_providers_path(nil_uuid, birth)

        expect(response).to have_http_status(:bad_gateway)
        expect(main.css('.fr-alert').text).to include('504')
      end

      it 'answers a requirement found in no answer with the error of the Italian instance' do
        [admin_common_services_requirement_path(birth), admin_common_services_requirement_procedures_path(birth),
         admin_common_services_requirement_country_path(birth, 'FR')].each do |path|
          get path

          expect(response).to have_http_status(:bad_gateway), path
        end
      end
    end

    it 'answers a requirement found in no answer with a 404 when every instance answered' do
      get admin_common_services_requirement_path('00000000-0000-0000-0000-999999999999')

      expect(response).to have_http_status(:not_found)
    end
  end

  # The Commission still holds Italian lists, which no page shows any more.
  it 'shows Italy among the providers of a requirement only where its own instance publishes' do
    stub_directory_signature
    commission = common_services_answer('eb_evidence_types_fi').first
      .gsub('<sdg:AdminUnitLevel1>FI</sdg:AdminUnitLevel1>', '<sdg:AdminUnitLevel1>IT</sdg:AdminUnitLevel1>')
    stub_directory_body('eb', 'evidence-types-by-requirement', commission)

    get admin_common_services_requirement_path('70061de0-cb4e-47d7-8593-28452d03b62e')

    expect(main.css('.fr-card__title').map(&:text).join).not_to include('Italie')
  end
end
