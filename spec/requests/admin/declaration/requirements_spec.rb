require 'rails_helper'

# Read against the whole catalogue the Evidence Broker really answers, 53
# requirements, of which France publishes for two in acceptance — `00000000-…`
# and `ffffffff-…` — and for none of the others.
RSpec.describe 'Admin::Declaration::Requirements' do
  let(:published) { 'https://sr.acc.oots.tech.ec.europa.eu/requirements/00000000-0000-0000-0000-000000000000' }
  let(:combined) { 'https://sr.acc.oots.tech.ec.europa.eu/requirements/ffffffff-ffff-ffff-ffff-ffffffffffff' }

  before do
    sign_in
    stub_code_list
    stub_directory_resolution
    stub_directory_body('eb', 'requirements-by-procedure', *common_services_answer('eb_requirements_catalogue'))
  end

  describe 'GET /admin/declaration/exigences' do
    it 'holds a place for the listing rather than sweeping the catalogue to render it' do
      get admin_declaration_requirements_path

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.css('h1').text).to include('Exigences européennes')
      expect(response.parsed_body.css('[data-controller="deferred"]').attr('data-deferred-url-value').value)
        .to eq(admin_declaration_requirements_path(listing: 1))
      expect(response.body).to include('Chargement de toutes les exigences')
      expect(response.headers['Deferred-Fragment']).to be_nil
      expect(a_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
        .with(query: hash_including('requirement-id'))).not_to have_been_made
    end

    it 'hangs from the declaration' do
      get admin_declaration_requirements_path

      expect(response.parsed_body.css('.fr-breadcrumb__link').map { |crumb| crumb.text.strip })
        .to eq(['Administration', 'Déclaration française', 'Exigences européennes'])
    end
  end

  describe 'GET /admin/declaration/exigences?listing=1 without a session' do
    it 'sends the visitor to the login page, and asks no directory' do
      reset!
      get admin_declaration_requirements_path(listing: 1)

      expect(response).to redirect_to(new_admin_session_path)
      expect(a_request(:get, %r{/rest/search})).not_to have_been_made
    end
  end

  describe 'GET /admin/declaration/exigences?listing=1' do
    before do
      stub_directory('eb', 'evidence-types-by-requirement', 'eb_requirements_vides')
      stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fr', requirement: published)
      stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_deux_fr', requirement: combined)
      stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_aucun_service_fr')
      stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_data_services_fr_1e4a95b7', evidence_type: tested_type)
    end

    let(:tested_type) do
      'https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/869a6748-bfc5-4de6-a0b4-ec0420f6b6a4'
    end

    def cards = response.parsed_body.css('#exigences-declarees .fr-card')

    def card(title) = cards.find { |found| found.at_css('.fr-card__title').text.strip == title }

    it 'gives every requirement of the catalogue a card, and counts them all' do
      get admin_declaration_requirements_path(listing: 1)

      expect(response).to have_http_status(:ok)
      expect(response.headers['Deferred-Fragment']).to eq('1')
      expect(cards.size).to eq(53)
      expect(response.parsed_body.css('#decompte-exigences-declarees').text).to include('53 résultats')
    end

    # The Evidence Broker carries a format only for a type with an OOTS data
    # model (`R-EB-SUB-C048`, `R-EB-SUB-C049`); the Data Service Directory says what every type
    # is distributed in (chapter 3.1.4 §4.3.2.1).
    it 'shows under a requirement the type France publishes for it, in the formats the Data Service Directory gives' do
      get admin_declaration_requirements_path(listing: 1)

      tested = card('(TEST) Test Requirement')
      expect(tested.text).to include('FR - Test Evidence Type')
      expect(tested.css('.entry__tag').map(&:text)).to eq(%w[application/json application/pdf])
      expect(a_request(:get, "#{DirectoryStubs::ACCEPTANCE}/dsd/rest/search")
        .with(query: hash_including('evidence-type-classification' => tested_type, 'country-code' => 'FR')))
        .to have_been_made.once
      expect(response.parsed_body.css('.fr-accordion').text).to include(tested_type, 'dataservices-by-evidencetype')
    end

    it 'shows the refusal of the Data Service Directory for another reason than an empty set' do
      stub_directory_signature
      stub_directory_body('dsd', 'dataservices-by-evidencetype',
        common_services_answer('dsd_aucun_service_fr').first.sub('DSD:ERR:0001', 'DSD:ERR:0002'), evidence_type: tested_type)

      get admin_declaration_requirements_path(listing: 1)

      expect(response.headers['Deferred-Fragment']).to eq('1')
      expect(response.parsed_body.css('.fr-alert').text).to include('DSD:ERR:0002')
    end

    it 'says so of a type the Data Service Directory publishes no service for' do
      stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_aucun_service_fr', evidence_type: tested_type)

      get admin_declaration_requirements_path(listing: 1)

      tested = card('(TEST) Test Requirement')
      expect(tested.css('.entry__tag')).to be_empty
      expect(tested.text).to include('Aucun format publié au Data Service Directory')
    end

    context 'when France publishes two combinations for one requirement' do
      before do
        stub_directory_signature
        stub_directory_body('eb', 'evidence-types-by-requirement', evidence_types_declaring_no_match_beside_types,
          requirement: combined)
      end

      it 'keeps them apart, as the page of a country does' do
        get admin_declaration_requirements_path(listing: 1)

        expect(card('(TEST) Test Requirement 2').css('.entry__group').size).to eq(2)
      end

      it 'counts it among the requirements France declares evidence for' do
        get admin_declaration_requirements_path(listing: 1)

        expect(card('(TEST) Test Requirement 2').ancestors('div').first['data-filter-keys']).to eq('declared')
      end
    end

    # No link to the providers, and no description between the title and the
    # types.
    it 'leads nowhere from a type, and says nothing between the title and the types' do
      get admin_declaration_requirements_path(listing: 1)

      expect(response.body).not_to include('Voir les fournisseurs', 'Ce qui satisfait')
      expect(cards.css('.entry-list--clickable')).to be_empty
      expect(cards.css('.fr-card__desc')).to be_empty
    end

    # The list beside the search keeps either side: where France declares an
    # evidence type, and where it declares none.
    it 'marks each requirement for the filter by whether France declares evidence for it' do
      get admin_declaration_requirements_path(listing: 1)

      expect(response.parsed_body.css('#etat-exigence option').pluck('value')).to eq(['', 'declared', 'undeclared'])
      keys = response.parsed_body.css('#exigences-declarees > *').pluck('data-filter-keys')
      expect(keys.tally).to eq('declared' => 2, 'undeclared' => 51)
    end

    it 'says so on a requirement France declares nothing for' do
      get admin_declaration_requirements_path(listing: 1)

      expect(card('Proof of birth').text)
        .to include("Aucun justificatif français n'est déclaré pour cette exigence.")
      expect(card('(TEST) Test Requirement').text).not_to include('Aucun justificatif français')
    end

    it 'asks the directory once per requirement, as the page of a country does' do
      get admin_declaration_requirements_path(listing: 1)

      expect(response.parsed_body.css('.fr-accordion').text).to include('53')
      expect(a_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
        .with(query: hash_including('requirement-id'))).to have_been_made.times(53)
    end

    # The page shows what the directories publish: a record the tables hold and
    # the directories do not is not shown.
    it 'reads nothing of the tables of the declaration, and writes nothing to them' do
      Declared::EvidenceType.create!(classification: 'https://sr/evidencetypeclassifications/FR/local',
        titles: { 'EN' => 'Only in the tables' })

      expect { get admin_declaration_requirements_path(listing: 1) }.not_to change(Declared::EvidenceType, :count)
      expect(response.body).not_to include('Only in the tables')
    end

    context 'when France declares it issues nothing for a requirement' do
      before do
        stub_directory_signature
        stub_directory_body('eb', 'evidence-types-by-requirement', evidence_types_declaring_no_match,
          requirement: published)
      end

      it 'counts it among the requirements France declares no evidence for' do
        get admin_declaration_requirements_path(listing: 1)

        expect(card('(TEST) Test Requirement').ancestors('div').first['data-filter-keys']).to eq('undeclared')
      end

      it 'says it as the page of a requirement does, rather than that nothing is declared' do
        get admin_declaration_requirements_path(listing: 1)

        tested = card('(TEST) Test Requirement')
        expect(tested.text).to include('Ce pays déclare ne délivrer aucun justificatif')
        expect(tested.text).not_to include('Aucun justificatif français')
      end
    end

    context 'when the directory refuses for another reason than an empty set' do
      before do
        stub_directory_signature
        stub_directory_body('eb', 'evidence-types-by-requirement',
          common_services_answer('eb_requirements_vides').first.sub('EB:ERR:0001', 'EB:ERR:0002'))
      end

      it 'renders the alert alone, where the page has already said where it is' do
        get admin_declaration_requirements_path(listing: 1)

        expect(response).to have_http_status(:ok)
        expect(response.headers['Deferred-Fragment']).to eq('1')
        expect(response.parsed_body.css('h1')).to be_empty
        expect(response.parsed_body.css('.fr-alert').text).to include('EB:ERR:0002')
      end
    end

    context 'when the directory cannot be reached at all' do
      it 'answers 502 when the Data Service Directory cannot be reached either' do
        stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/dsd/rest/search").with(query: hash_including({}))
          .to_timeout

        get admin_declaration_requirements_path(listing: 1)

        expect(response).to have_http_status(:bad_gateway)
        expect(response.body).to include('Annuaire injoignable')
      end

      it 'answers 502 with the alert the deferred fetch will show' do
        stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search").with(query: hash_including({}))
          .to_timeout

        get admin_declaration_requirements_path(listing: 1)

        expect(response).to have_http_status(:bad_gateway)
        expect(response.headers['Deferred-Fragment']).to eq('1')
        expect(response.body).to include('Annuaire injoignable')
      end
    end

    it 'stands in English when English was chosen' do
      cookies[:locale] = 'en'
      get admin_declaration_requirements_path(listing: 1)

      expect(card('Proof of birth').text)
        .to include('No French evidence is declared for this requirement.')
    end
  end
end
