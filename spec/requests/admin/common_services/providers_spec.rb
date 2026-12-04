require 'rails_helper'

RSpec.describe 'Admin::CommonServices::Providers' do
  let(:test_requirement) { '00000000-0000-0000-0000-000000000000' }
  let(:finnish_type) { '19f0783e-7cdc-4146-9ff9-e331514ffb74' }
  let(:data_model) { 'https://sr.acc.oots.tech.ec.europa.eu/datamodels/SDG-CertificateOfBirth' }
  let(:published) { common_services_answer('dsd_data_services_fi').first }
  let(:undistributed) { published.sub(%r{<sdg:DistributedAs>.*?</sdg:DistributedAs>}m, '') }
  let(:structured) do
    published.sub('<sdg:Format>application/pdf</sdg:Format>', '<sdg:Format>application/xml</sdg:Format>')
  end
  let(:modelled) do
    structured.sub('</sdg:DistributedAs>', "<sdg:ConformsTo>#{data_model}</sdg:ConformsTo></sdg:DistributedAs>")
  end
  # A rule the page names is a rule the page lets one read: the Schematron file
  # is where its identifier is written.
  let(:schematron) { 'https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch' }
  let(:blanked) do
    published
      .sub('<sdg:Format>application/pdf</sdg:Format>', '<sdg:Format/>')
      .sub(%r{<sdg:Identifier>[^<]+</sdg:Identifier>}, '<sdg:Identifier/>')
      .sub(%r{<sdg:AuthenticationLevelOfAssurance>[^<]+</sdg:AuthenticationLevelOfAssurance>},
        '<sdg:AuthenticationLevelOfAssurance/>')
  end
  let(:json) do
    published.sub(%r{<sdg:DistributedAs>.*?</sdg:DistributedAs>}m,
      '<sdg:DistributedAs><sdg:Format>application/json</sdg:Format></sdg:DistributedAs>')
  end
  let(:json_then_pdf) do
    json.sub('</sdg:DistributedAs>',
      '</sdg:DistributedAs><sdg:DistributedAs><sdg:Format>application/pdf</sdg:Format></sdg:DistributedAs>')
  end

  before do
    sign_in
    stub_code_list
    stub_directory_resolution
    stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_catalogue')
    stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fi')
    stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_data_services_fi')
  end

  def visit_providers(type: nil)
    get admin_common_services_requirement_evidence_type_providers_path(test_requirement, type || finnish_type)
  end

  # The publisher names the organisation holding the evidence, the access
  # service the gateway carrying messages to it: conflating them is the mistake
  # the page must not invite.
  it 'tells the provider apart from the access point reaching it' do
    visit_providers

    expect(response.body).to include('Keha v. 2.0', 'FIKEHA02', 'AP_FI_03')
  end

  # The identifier the directory assigns to the pairing, which an outgoing
  # request writes into its `DataServiceEvidenceType` slot.
  it 'shows what the directory says of the service itself' do
    visit_providers

    expect(response.body).to include('41170824-15d9-4c16-984e-63b75b937b8c', 'Substantial')
  end

  # R-DSD-RESP-S027 (FATAL) makes `sdg:DistributedAs` mandatory, so a service
  # published without one is an anomaly of the directory. The acceptance
  # environment holds none — its thirteen answers all carry a distribution — so
  # the answer is built here, and its signature doubled: the captures are signed
  # over their bytes and none of them can be edited.
  it 'names a distribution the directory published nothing of' do
    stub_directory_signature
    stub_directory_body('dsd', 'dataservices-by-evidencetype', undistributed)

    visit_providers

    expect(response.body).to include('Aucune distribution publiée', 'R-DSD-RESP-S027',
      "#{schematron}/DSD-RESP-S.sch")
  end

  # An element published empty reads as an empty string and not as nothing, so a
  # dash conditioned on nil alone renders a blank badge — the very gap this page
  # exists to name, hidden by the shape of the value rather than by its absence.
  it 'renders a dash for every value the directory published empty' do
    stub_directory_signature
    stub_directory_body('dsd', 'dataservices-by-evidencetype', blanked)

    visit_providers

    expect(response.body).to include('entry__tag">—<', 'Identifiant du service <code>—</code>',
      'Niveau de garantie <strong>—</strong>')
  end

  # The data model of the distribution (R-DSD-RESP-C010) and the EDM versions of
  # the access point (R-DSD-RESP-C015) are two elements under two parents, and
  # the page must not let them be read as one: the two labels share no word.
  it 'names the data model of the distribution apart from the access point versions' do
    stub_directory_signature
    stub_directory_body('dsd', 'dataservices-by-evidencetype', modelled)

    visit_providers

    expect(response.body).to include("Modèle de données <code>#{data_model}</code>",
      'versions déclarées <code>oots-edm:v2.0</code>')
  end

  # The same empty value, and two opposite verdicts. C039 makes the data model
  # mandatory beside an XML distribution published without an unstructured one,
  # and the acceptance environment holds no such entry: like the badge above,
  # this state is only ever seen in a spec — a console is written for the case
  # one hopes not to meet.
  it 'accuses the directory where the rules require a data model it did not publish' do
    stub_directory_signature
    stub_directory_body('dsd', 'dataservices-by-evidencetype', structured)

    visit_providers

    expect(response.body).to include('Modèle de données manquant', 'R-DSD-RESP-C039',
      "#{schematron}/DSD-RESP-C.sch")
  end

  it 'accuses a JSON distribution published alone without a data model under C041' do
    stub_directory_signature
    stub_directory_body('dsd', 'dataservices-by-evidencetype', json)

    visit_providers

    expect(response.body).to include('application/json', 'Modèle de données manquant', 'R-DSD-RESP-C041')
  end

  # Every distribution is shown; C041 excuses the JSON published beside the PDF
  # from a data model, which a dash would render as a gap.
  it 'shows every distribution, the data model waived by distribution' do
    stub_directory_signature
    stub_directory_body('dsd', 'dataservices-by-evidencetype', json_then_pdf)

    visit_providers

    card = response.parsed_body.text.squish
    expect(card).to match(%r{application/json .*Modèle de données non exigé.* application/pdf})
    expect(response.body).to include('R-DSD-RESP-C041')
    expect(response.body).not_to include('Modèle de données manquant')
  end

  # The verdict is read distribution by distribution: a modelled XML beside an
  # unmodelled JSON, with no unstructured one to excuse it, shows the model on
  # the first and accuses the second alone.
  it 'judges the data model of each structured distribution apart' do
    stub_directory_signature
    stub_directory_body('dsd', 'dataservices-by-evidencetype',
      modelled.sub('</sdg:DistributedAs>',
        '</sdg:DistributedAs><sdg:DistributedAs><sdg:Format>application/json</sdg:Format></sdg:DistributedAs>'))

    visit_providers

    card = response.parsed_body.text.squish
    expect(card).to match(%r{application/xml .*#{Regexp.escape(data_model)}.* application/json .*Modèle de données manquant})
    expect(response.body).to include('R-DSD-RESP-C041')
    expect(response.body).not_to include('R-DSD-RESP-C039')
  end

  # R-DSD-RESP-C067 forbids the value beside an unstructured distribution, and
  # the captured Finnish answer publishes a PDF: an empty line there would
  # announce a gap the rule itself creates.
  it 'leaves the data model off a distribution the rules forbid one on' do
    visit_providers

    expect(response.body).to include('application/pdf')
    expect(response.body).not_to include('Modèle de données')
  end

  # The console asks the directory exactly as the application does, and neither
  # filters on a version: what a gateway declares is shown rather than sorted
  # on, which is what makes a 1.2 correspondent visible here.
  it 'shows the EDM versions the access point declares, and asks for no version' do
    visit_providers

    expect(response.body).to include('oots-edm:v2.0')
    expect(a_request(:get, "#{DirectoryStubs::ACCEPTANCE}/dsd/rest/search")
      .with(query: hash_excluding('specification'))).to have_been_made
  end

  # An evidence type is published by one jurisdiction — its Semantic Repository
  # identifier carries it — so asking another country for it can only come back
  # empty. The country is read off the type rather than left to a filter, which
  # is also how the request path pairs them.
  it 'asks the directory for the country that publishes the type' do
    visit_providers

    expect(a_request(:get, "#{DirectoryStubs::ACCEPTANCE}/dsd/rest/search")
      .with(query: hash_including('country-code' => 'FI',
        'evidence-type-classification' => a_string_including('/FI/')))).to have_been_made
    expect(response.body).to include('en Finlande')
  end

  # « No provider in this country » is the answer the page was opened to get:
  # it belongs beside the question, not on a page of its own.
  it 'shows a refusal in place, keeping the question on screen' do
    stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_aucun_service_fr')

    visit_providers

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('DSD:ERR:0001', 'Qui délivre')
  end

  it 'says the code once, and what happened above it' do
    stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_aucun_service_fr')

    visit_providers

    expect(response.body.scan('DSD:ERR:0001').size).to eq(1)
    expect(response.parsed_body.css('.fr-alert__title').text).to eq("L'annuaire a refusé")
  end

  # This page keeps its own rescue, to show a refusal in place; an outage has
  # nothing to be shown beside and goes up to the 502 the console renders.
  it 'answers 502 when the Data Service Directory cannot be reached' do
    stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/dsd/rest/search")
      .with(query: hash_including({})).to_timeout

    visit_providers

    expect(response).to have_http_status(:bad_gateway)
    expect(response.body).to include('Annuaire injoignable')
  end

  # Italy runs its own Data Service Directory, which refuses the interface
  # `oots-cs:v2.0` on acceptance by a 400 under its own EdDSA signature, and
  # answers under `oots-cs:v1.2`: the page shows that answer, verified against
  # the certificate declared for Italy, and says which interface it came in.
  # Only the Evidence Broker's answer is made Italian by hand, and only its
  # signature doubled.
  context 'when the type is published by Italy' do
    let(:italian_store) { Rails.root.join('config/certificats/services_communs_it_acc.pem').to_s }
    let(:italian_search) { "#{DirectoryStubs::ACCEPTANCE}/dsd/rest/search" }

    before do
      italian = common_services_answer('eb_evidence_types_fi').first
        .gsub('<sdg:AdminUnitLevel1>FI</sdg:AdminUnitLevel1>', '<sdg:AdminUnitLevel1>IT</sdg:AdminUnitLevel1>')
      stub_directory_body('eb', 'evidence-types-by-requirement', italian)
      allow(CommonServicesSignature).to receive(:new).and_wrap_original do |original, **options|
        next original.call(**options) if options[:trust_store_path] == italian_store

        instance_double(CommonServicesSignature, verify!: true)
      end

      stub_italian('oots-cs:v2.0', 'dsd_refus_version_it', status: 400)
      stub_italian('oots-cs:v1.2', 'dsd_data_services_it_v12')
    end

    def stub_italian(version, fixture, status: 200)
      answer, headers = common_services_answer(fixture)
      stub_request(:get, italian_search)
        .with(query: hash_including('country-code' => 'IT'), headers: { 'Accept-Version' => version })
        .to_return(status:, body: answer, headers:)
    end

    def badge = response.parsed_body.at_css('main .fr-badge.fr-badge--sm.fr-badge--info.fr-badge--no-icon')

    def accept_version_line = response.parsed_body.css('main .fr-accordion p code').map(&:text).last(2)

    it 'shows what the Italian directory answers under the fallback, verified against its own certificate' do
      visit_providers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.at_css('main').text).to include("Agenzia per L'Italia Digitale", 'apsdgit', 'oots-edm:v1.2')
      expect(a_request(:get, italian_search).with(query: hash_including('country-code' => 'IT'),
        headers: { 'Accept-Version' => 'oots-cs:v1.2' })).to have_been_made.once
      expect(CommonServicesSignature).to have_received(:new).with(trust_store_path: italian_store, signer_unit: nil)
    end

    it 'badges the answer with its interface between the lead and the first card, with no sentence' do
      visit_providers

      main = response.parsed_body.at_css('main')
      expect(badge.text.strip).to eq('Common Services 1.2')
      expect(badge.previous_element['class']).to include('fr-text--lead')
      expect(badge.next_element['class']).to include('fr-card')
      expect(main.css('.fr-badge--no-icon').size).to eq(1)
    end

    it 'says the same in English' do
      get admin_common_services_requirement_evidence_type_providers_path(test_requirement, finnish_type, locale: 'en')
      visit_providers

      expect(response.parsed_body.at_css('html')['lang']).to eq('en')
      expect(badge.text.strip).to eq('Common Services 1.2')
    end

    it 'ends the query performed with the version the answer came in' do
      visit_providers

      expect(accept_version_line).to eq(['Accept-Version', 'oots-cs:v1.2'])
    end

    it 'badges a refusal under the fallback above the alert saying the directory refused' do
      stub_italian('oots-cs:v1.2', 'dsd_aucun_service_it_v12')

      visit_providers

      expect(response.body).to include('DSD:ERR:0001')
      expect(badge.next_element['class']).to include('fr-alert')
    end
  end

  it 'badges the version asked first, and ends the query with it, when the answer came under it' do
    visit_providers

    expect(response.parsed_body.at_css('main .fr-badge--no-icon').text.strip).to eq('Common Services 2.0')
    expect(response.parsed_body.css('main .fr-accordion p code').map(&:text).last(2)).to eq(['Accept-Version', 'oots-cs:v2.0'])
  end

  # A link kept from another evidence type still carries its country in the
  # address. The list that publishes the type is what decides, failing which the
  # response would come back empty with nothing to say why.
  it 'ignores a country the address still carries' do
    get admin_common_services_requirement_evidence_type_providers_path(
      test_requirement, finnish_type, country_code: 'IT',
    )

    expect(a_request(:get, "#{DirectoryStubs::ACCEPTANCE}/dsd/rest/search")
      .with(query: hash_including('country-code' => 'FI'))).to have_been_made
  end

  it 'answers 404 for an evidence type the requirement does not carry' do
    visit_providers(type: '00000000-0000-0000-0000-999999999999')

    expect(response).to have_http_status(:not_found)
  end
end
