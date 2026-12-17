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

    it 'keeps reading past the cache into the listing when the end of a submission asks it' do
      get admin_declaration_requirements_path(relue: 1)

      expect(response.parsed_body.css('[data-controller="deferred"]').attr('data-deferred-url-value').value)
        .to eq(admin_declaration_requirements_path(listing: 1, relue: 1))
    end

    context 'with a last submission' do
      let(:submission) { create(:lcm_submission, sent_at: 1.minute.ago) }

      def status = response.parsed_body.at_css('#etat-soumission')

      it 'says to any agent that it waits for its answer' do
        submission
        get admin_declaration_requirements_path

        expect(status['class']).to include('fr-alert--info')
      end

      it 'warns once its deadline is past' do
        submission.update!(opened_at: 61.minutes.ago, sent_at: 61.minutes.ago)
        get admin_declaration_requirements_path

        expect(status['class']).to include('fr-alert--warning')
        expect(status.text).to include("une heure après l'enregistrement")
      end

      it 'describes the failure that came since' do
        LcmResponse.create!(submission:, received_at: Time.current, status: LcmResponseParser::FAILURE,
          exceptions: [{ 'code' => 'LCM:ERR:0003', 'message' => 'Soumission refusée', 'detail' => 'R-LCM-SUB-S073' }])
        submission.settle!(LcmSubmission::FAILED)
        get admin_declaration_requirements_path

        expect(status['class']).to include('fr-alert--error')
        expect(status.text).to include('LCM:ERR:0003 : Soumission refusée', 'R-LCM-SUB-S073')
      end

      it 'says nothing of a success' do
        submission.settle!(LcmSubmission::SUCCEEDED)
        get admin_declaration_requirements_path

        expect(status).to be_nil
      end

      it 'leads no mere reader to the page of the submission' do
        submission
        get admin_declaration_requirements_path

        expect(status.css('a')).to be_empty
      end
    end

    # RG6 and RG9 of OOTS-397.
    context 'with a submission still preparing' do
      let(:submission) { create(:lcm_submission, :preparing, opened_at: 1.minute.ago) }

      def status = response.parsed_body.at_css('#etat-soumission')

      it 'says to any agent that it prepares' do
        submission
        get admin_declaration_requirements_path

        expect(status['class']).to include('fr-alert--info')
        expect(status.text).to include('se prépare')
        expect(status.css('a')).to be_empty
      end

      it 'leads an administrator to its page' do
        Administrator.appoint(ProConnectStubs::AGENT_EMAIL)
        submission
        get admin_declaration_requirements_path

        expect(status.at_css('a')['href']).to eq(admin_declaration_submission_path(submission))
      end

      it 'says nothing left once its deadline is past, never that it went unanswered' do
        submission.update!(opened_at: 61.minutes.ago)
        get admin_declaration_requirements_path

        expect(status['class']).to include('fr-alert--error')
        expect(status.text).to include("ne s'est pas préparée en une heure", "rien n'a été envoyé")
      end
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
      stub_directory('eb', 'evidence-types-by-requirement', 'eb_requirements_empty')
      stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fr', requirement: published)
      stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_two_fr', requirement: combined)
      stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_no_service_fr')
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
      expect(response.parsed_body.css('#decompte-exigences-declarees').text)
        .to include('53 résultats, dont 2 avec un justificatif français renseigné')
    end

    # The browser recounts both as the search and the list narrow: it is handed
    # the forms of the part, and the filter key that names what it counts.
    it 'hands the browser the forms of the requirements with French evidence' do
      get admin_declaration_requirements_path(listing: 1)

      tally = response.parsed_body.at_css('#decompte-exigences-declarees')
      expect(tally['data-tally-part-filter']).to eq('declared')
      expect(JSON.parse(tally['data-tally-part'])['other']).to eq('COUNT avec un justificatif français renseigné')
      expect(JSON.parse(tally['data-tally'])['other']).to eq('COUNT résultats, dont PART')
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
        common_services_answer('dsd_no_service_fr').first.sub('DSD:ERR:0001', 'DSD:ERR:0002'), evidence_type: tested_type)

      get admin_declaration_requirements_path(listing: 1)

      expect(response.headers['Deferred-Fragment']).to eq('1')
      expect(response.parsed_body.css('.fr-alert').text).to include('DSD:ERR:0002')
    end

    it 'says so of a type the Data Service Directory publishes no service for' do
      stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_no_service_fr', evidence_type: tested_type)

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

      it 'offers an administrator no addition there' do
        reset!
        sign_in_as_administrator
        get admin_declaration_requirements_path(listing: 1)

        expect(card('(TEST) Test Requirement').text).not_to include('Ajouter un justificatif français')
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
          common_services_answer('eb_requirements_empty').first.sub('EB:ERR:0001', 'EB:ERR:0002'))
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

    it 'offers an agent nobody named administrator no action' do
      get admin_declaration_requirements_path(listing: 1)

      expect(response.body).not_to include('Ajouter un justificatif français', '/justificatifs/')
    end

    context 'with an administrator' do
      before do
        reset!
        sign_in_as_administrator
      end

      it 'offers to change a type published under one data service' do
        get admin_declaration_requirements_path(listing: 1)

        expect(card('(TEST) Test Requirement').css('a').map { |link| link.text.strip }).to include('Modifier')
      end

      it 'offers to add a French evidence type to the right of the title, beside what France publishes too' do
        get admin_declaration_requirements_path(listing: 1)

        heading = card('Proof of birth').at_css('.fr-grid-row')
        expect(heading.css('> div').pluck('class')).to eq(%w[fr-col fr-col-auto])
        expect(heading.at_css('.fr-col .fr-card__title').text).to include('Proof of birth')
        expect(heading.at_css('.fr-col-auto').text).to include('Ajouter un justificatif français')
        expect(card('(TEST) Test Requirement').text).to include('Ajouter un justificatif français')
      end

      it 'does not offer to change a type published under two data services' do
        stub_directory_signature
        body = common_services_answer('dsd_data_services_fr_1e4a95b7').first
        object = body[%r{<rim:RegistryObject .*</rim:RegistryObject>}m]
        stub_directory_body('dsd', 'dataservices-by-evidencetype', body.sub(object, object + object.sub(/id="[^"]+"/, 'id="urn:uuid:00000000-0000-4000-8000-000000000099"')),
          evidence_type: tested_type)

        get admin_declaration_requirements_path(listing: 1)

        expect(card('(TEST) Test Requirement').text).not_to include('Modifier')
      end

      it 'reads the directories past the cache when asked' do
        allow(CommonServicesQuery).to receive(:new).and_call_original

        get admin_declaration_requirements_path(listing: 1, relue: 1)

        expect(CommonServicesQuery).to have_received(:new).with(CommonServicesInstance::EVIDENCE_BROKER, fresh: true)
        expect(CommonServicesQuery).to have_received(:new).with(CommonServicesInstance::DATA_SERVICE_DIRECTORY, fresh: true)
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
