require 'rails_helper'

RSpec.describe 'Admin::FrenchDeclaration::Requirements' do
  let(:specimen) { Oots::DeclarationSpecimen.new }
  let(:requirement_uuid) { Oots::DeclarationSpecimen::REQUIREMENT.split('/').last }
  let(:test_uuid) { Oots::DeclarationSpecimen::TEST_REQUIREMENT.split('/').last }
  let(:other_uuid) { DeclarationCatalogueStubs::OTHER_REQUIREMENT.split('/').last }

  before do
    specimen.declaration.persist!
    stub_declaration_catalogue
  end

  def rows = response.parsed_body.css('.declared-requirements__row')

  def row(label) = rows.find { |found| found.at_css('a').text.strip == label }

  describe 'GET /admin/declaration' do
    it 'names the environment and leads to the requirements, procedures and parties' do
      sign_in

      get admin_french_declaration_root_path

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.text).to include('Acceptation')
      expect(response.parsed_body.css("a[href='#{admin_french_declaration_procedures_path}']")).not_to be_empty
      expect(response.parsed_body.css("a[href='#{admin_french_declaration_parties_path}']")).not_to be_empty
    end

    it 'says, without opening one, what France declared for each requirement' do
      sign_in

      get admin_french_declaration_root_path

      expect(row('Proof of student status').text).to include('1 réponse française', 'Démarche T1', 'Démarche T2')
      expect(row('Proof of residence')['data-filter-keys']).to eq('undeclared')
      expect(row('Proof of student status')['data-filter-keys']).to eq('declared')
    end

    it 'marks a requirement the declaration holds and the Evidence Broker does not publish' do
      stub_declaration_catalogue(default_catalogue.first(1))
      sign_in

      get admin_french_declaration_root_path

      expect(row('(TEST) Test Requirement').text).to include("Non publiée par l'Evidence Broker")
      expect(row('Proof of student status').text).not_to include('Non publiée')
    end

    it "shows the declaration's requirements alone when the catalogue cannot be read, and says so" do
      stub_unreadable_declaration_catalogue
      sign_in

      get admin_french_declaration_root_path

      expect(response.parsed_body.text).to include("Le catalogue de l'Evidence Broker n'a pas pu être lu")
      expect(rows.map { it.at_css('a').text.strip }).to contain_exactly('Preuve du statut étudiant', '(TEST) Test Requirement')
      expect(rows.text).not_to include('Non publiée')
    end

    it 'offers no action to an agent nobody named administrator' do
      sign_in

      get admin_french_declaration_root_path

      expect(response.parsed_body.css("form[action='#{admin_french_declaration_comparison_path}']")).to be_empty
    end

    it 'says the difference was never read' do
      sign_in

      get admin_french_declaration_root_path

      expect(response.parsed_body.text).to include("L'écart avec les annuaires n'a jamais été lu")
    end

    it 'shows the difference kept, with its time, without reading the directories again' do
      DeclarationComparison.create!(read_at: Time.zone.local(2026, 12, 2, 14, 2),
        differences: [{ 'group' => 'added', 'kind' => 'evidence_types', 'key' => Oots::DeclarationSpecimen::ATTESTATION }])
      allow(Directories::FrenchDeclaration).to receive(:new)
      sign_in

      get admin_french_declaration_requirement_path(test_uuid)

      expect(response.parsed_body.text).to include('14h02', '1 écart')
      expect(response.parsed_body.css('.fr-badge--new').text).to include('Non publié')
      expect(Directories::FrenchDeclaration).not_to have_received(:new)
    end
  end

  describe 'GET /admin/declaration/exigences/:uuid' do
    it 'shows each alternative, the evidence types of a combination of several, and the procedures' do
      sign_in

      get admin_french_declaration_requirement_path(requirement_uuid)

      body = response.parsed_body.text
      expect(body).to include('Statut étudiant et attestation', '2 justificatifs ensemble', 'Statut étudiant', "Attestation d'inscription")
      expect(body).to include('T1', 'Demande de bourse')
    end

    it 'offers the gestures to an administrator only' do
      sign_in

      get admin_french_declaration_requirement_path(other_uuid)
      expect(response.parsed_body.css('form').pluck('action')).not_to include(admin_french_declaration_requirement_evidence_types_path(other_uuid))

      sign_in_as_administrator
      get admin_french_declaration_requirement_path(other_uuid)
      actions = response.parsed_body.css('form').pluck('action')
      expect(actions).to include(admin_french_declaration_requirement_evidence_types_path(other_uuid),
        admin_french_declaration_requirement_answers_path(other_uuid), admin_french_declaration_requirement_no_match_path(other_uuid))
    end

    it 'does not offer to declare no match where evidence answers' do
      sign_in_as_administrator

      get admin_french_declaration_requirement_path(requirement_uuid)

      expect(response.parsed_body.css("form[action='#{admin_french_declaration_requirement_no_match_path(requirement_uuid)}']")).to be_empty
    end

    it 'answers 404 for a requirement neither published nor declared' do
      sign_in

      get admin_french_declaration_requirement_path('11111111-2222-4333-8444-555555555555')

      expect(response).to have_http_status(:not_found)
    end

    it 'reads in English when English is chosen' do
      sign_in_as_administrator
      get admin_french_declaration_requirement_path(requirement_uuid, locale: 'en')
      follow_redirect!

      expect(response.parsed_body.text).to include('What meets it in France', '2 evidence types together', 'New evidence meets it alone')
    end
  end
end
