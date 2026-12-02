require 'rails_helper'

RSpec.describe 'Admin::FrenchDeclaration gestures' do
  let(:specimen) { Oots::DeclarationSpecimen.new }
  let(:requirement) { Oots::DeclarationSpecimen::REQUIREMENT }
  let(:test_requirement) { Oots::DeclarationSpecimen::TEST_REQUIREMENT }
  let(:other) { DeclarationCatalogueStubs::OTHER_REQUIREMENT }

  def uuid(identifier) = identifier.split('/').last

  def type(classification) = Declared::EvidenceType.find_by!(classification:)

  def student_status = type(Oots::DeclarationSpecimen::STUDENT_STATUS)

  def attestation = type(Oots::DeclarationSpecimen::ATTESTATION)

  def lists_of(identifier) = Declared::Requirement.find_by(identifier:)&.evidence_type_lists.to_a

  def new_evidence_type(**overrides)
    { evidence_type: { title_en: 'Birth certificate', title_fr: '', description_en: '', description_fr: '',
                       formats: ['application/pdf'], level_of_assurance: 'Substantial', requirements: [test_requirement] }
          .merge(overrides) }
  end

  before do
    specimen.declaration.persist!
    stub_declaration_catalogue
    sign_in_as_administrator
  end

  describe 'an agent nobody named administrator' do
    before { Administrator.delete_all }

    it 'is refused every write, and the declaration is unchanged' do
      expect {
        post admin_french_declaration_requirement_evidence_types_path(uuid(other)), params: new_evidence_type
        post admin_french_declaration_requirement_no_match_path(uuid(other))
        delete admin_french_declaration_evidence_type_path(attestation, confirmed: 1)
      }.not_to(change { Declaration.load.entries.map(&:published) })

      expect(response).to redirect_to(admin_restricted_access_path)
    end
  end

  describe 'a new evidence type meeting a requirement alone' do
    it 'declares the type, its data service at the provider and access point, and one combination per requirement' do
      post admin_french_declaration_requirement_evidence_types_path(uuid(other)), params: new_evidence_type

      expect(response).to redirect_to(admin_french_declaration_requirement_path(uuid(other)))
      created = Declared::EvidenceType.find_by!("titles->>'EN' = 'Birth certificate'")
      expect(created.classification).to match(%r{\Ahttps://sr\.acc\.oots\.tech\.ec\.europa\.eu/evidencetypeclassifications/FR/\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z})
      expect(created.data_service).to have_attributes(level_of_assurance: 'Substantial', formats: ['application/pdf'])
      expect(created.data_service.evidence_provider.identifier).to eq('13002526500013')
      expect(created.data_service.access_service.identifier).to eq('AP_FR_01')
      expect(created.evidence_type_lists.map { [it.requirement.identifier, it.names] })
        .to contain_exactly([other, { 'EN' => 'Birth certificate' }], [test_requirement, { 'EN' => 'Birth certificate' }])
    end

    it 'brings in a requirement from the catalogue under what the Evidence Broker publishes' do
      post admin_french_declaration_requirement_evidence_types_path(uuid(other)), params: new_evidence_type(requirements: [])

      expect(Declared::Requirement.find_by!(identifier: other))
        .to have_attributes(names: { 'EN' => 'Proof of residence' }, descriptions: { 'EN' => 'Where the person lives.' })
    end

    it 'adds nothing missing to the combined submission, a JSON format beside a PDF' do
      post admin_french_declaration_requirement_evidence_types_path(uuid(other)),
        params: new_evidence_type(formats: %w[application/pdf application/json])

      created = Declared::EvidenceType.find_by!("titles->>'EN' = 'Birth certificate'")
      expect(created.distributions).to eq([])
      expect(created.data_service.formats).to eq(%w[application/pdf application/json])
      expect(Declaration.load.missing).to be_empty
    end

    {
      'without an English name' => [{ title_en: '' }, 'Nom (anglais) doit être rempli(e)'],
      'with a description of 513 characters' => [{ description_en: 'a' * 513 }, 'Description (anglais) est trop long'],
      'without a format' => [{ formats: [] }, 'Formats délivrés doit en compter un au moins'],
      'without a level of assurance' => [{ level_of_assurance: '' }, 'Niveau de garantie doit être choisi'],
      'with JSON alone' => [{ formats: ['application/json'] }, 'R-DSD-SUB_RF-C040'],
    }.each do |case_name, (overrides, message)|
      it "refuses a form #{case_name}, naming the field and keeping what was typed" do
        expect {
          post admin_french_declaration_requirement_evidence_types_path(uuid(other)), params: new_evidence_type(**overrides)
        }.not_to change(Declared::EvidenceType, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.text).to include(message)
        expect(response.parsed_body.at_css('#nouveau-justificatif').parent.at_css('[aria-expanded="true"]')).to be_present
        expect(response.parsed_body.at_css('#evidence_type_title_fr')).to be_present
      end
    end
  end

  describe 'an evidence type already declared' do
    it 'meets one more requirement alone with a combination of it alone, and no new type or service' do
      expect {
        post admin_french_declaration_requirement_answers_path(uuid(other)), params: { evidence_type_id: student_status.id }
      }.to change(Declared::EvidenceTypeList, :count).by(1)

      expect([Declared::EvidenceType.count, Declared::DataService.count]).to eq([2, 2])

      list = lists_of(other).sole
      expect(list.evidence_types).to eq([student_status])
      expect(list.names).to eq({ 'EN' => 'Student status' })
    end

    it 'keeps its classification and service when revised' do
      before = [student_status.classification, student_status.data_service.identifier]

      patch admin_french_declaration_evidence_type_path(student_status, from: uuid(requirement)), params: { evidence_type: {
        title_en: 'Student status', title_fr: 'Statut d’étudiant', description_en: '', description_fr: '',
        formats: %w[application/json application/pdf image/png], level_of_assurance: 'High',
      } }

      expect(response).to redirect_to(admin_french_declaration_requirement_path(uuid(requirement)))
      revised = student_status
      expect([revised.classification, revised.data_service.identifier]).to eq(before)
      expect(revised.titles['FR']).to eq('Statut d’étudiant')
      expect(revised.data_service.distributions).to include(
        { 'format' => 'application/json', 'languages' => [], 'conforms_to' => Oots::DeclarationSpecimen::DATA_MODEL },
        { 'format' => 'image/png', 'languages' => [], 'conforms_to' => nil },
      )
    end
  end

  describe 'removing an evidence type from a requirement' do
    before do
      post admin_french_declaration_requirement_answers_path(uuid(other)), params: { evidence_type_id: attestation.id }
    end

    it 'removes its combination there and keeps the type while another holds it' do
      delete admin_french_declaration_requirement_answer_path(uuid(other), attestation)

      expect(lists_of(other)).to be_empty
      expect(Declared::Requirement.find_by(identifier: other)).to be_nil
      expect(attestation).to be_present
    end
  end

  describe 'removing the last combination of an evidence type' do
    before do
      post admin_french_declaration_requirement_evidence_types_path(uuid(other)), params: new_evidence_type(requirements: [])
    end

    let(:created) { Declared::EvidenceType.find_by!("titles->>'EN' = 'Birth certificate'") }

    it 'asks a confirmation that names it, then removes it with its data service' do
      delete admin_french_declaration_requirement_answer_path(uuid(other), created)

      expect(response.parsed_body.text).to include('Quittent la déclaration', 'Birth certificate')
      expect(Declared::EvidenceType.exists?(created.id)).to be(true)

      delete admin_french_declaration_requirement_answer_path(uuid(other), created, confirmed: 1)

      expect(Declared::EvidenceType.exists?(created.id)).to be(false)
      expect(Declared::DataService.where(evidence_type_id: created.id)).to be_empty
    end
  end

  describe 'withdrawing an evidence type from the declaration' do
    it 'is refused while a combination of several holds it, naming that combination' do
      delete admin_french_declaration_evidence_type_path(attestation, confirmed: 1, from: uuid(requirement))

      follow_redirect!
      expect(response.parsed_body.text).to include('Statut étudiant et attestation')
      expect(attestation).to be_present
    end

    it 'removes the type, its service and its combinations of it alone once confirmed' do
      post admin_french_declaration_requirement_evidence_types_path(uuid(other)), params: new_evidence_type
      created = Declared::EvidenceType.find_by!("titles->>'EN' = 'Birth certificate'")

      delete admin_french_declaration_evidence_type_path(created)
      expect(response.parsed_body.css("input[type=submit][value='Confirmer le retrait']")).to be_present

      delete admin_french_declaration_evidence_type_path(created, confirmed: 1)
      expect(Declared::EvidenceType.exists?(created.id)).to be(false)
      expect(Declared::EvidenceTypeList.joins(:evidence_types).where(declared_evidence_types: { id: created.id })).to be_empty
      expect(lists_of(test_requirement).size).to eq(1)
    end
  end

  describe 'combinations of several' do
    it 'adds a named one' do
      post admin_french_declaration_requirement_combinations_path(uuid(other)),
        params: { combination: { name_en: 'Status and attestation', evidence_type_ids: [student_status.id, attestation.id] } }

      follow_redirect!
      expect(response.parsed_body.text).to include('Status and attestation', '2 justificatifs ensemble')
    end

    it 'refuses one evidence type alone, or no name' do
      expect {
        post admin_french_declaration_requirement_combinations_path(uuid(other)),
          params: { combination: { name_en: '', evidence_type_ids: [student_status.id] } }
      }.not_to change(Declared::EvidenceTypeList, :count)

      expect(response.parsed_body.text).to include('doivent être deux au moins', 'Nom de la combinaison (anglais) doit être rempli(e)')
    end

    it 'names, before removing one, an evidence type that leaves with it' do
      combination = lists_of(requirement).find(&:compound?)
      post admin_french_declaration_requirement_answers_path(uuid(test_requirement)), params: { evidence_type_id: student_status.id }
      delete admin_french_declaration_requirement_answer_path(uuid(test_requirement), attestation)

      delete admin_french_declaration_requirement_combination_path(uuid(requirement), combination)
      expect(response.parsed_body.css('.fr-alert').text).to include("Attestation d'inscription")

      delete admin_french_declaration_requirement_combination_path(uuid(requirement), combination, confirmed: 1)
      expect(Declared::EvidenceType.find_by(classification: Oots::DeclarationSpecimen::ATTESTATION)).to be_nil
      expect(student_status).to be_present
    end
  end

  describe 'no French evidence' do
    it 'is declared as a combination without evidence type, NoMatch, and taken back' do
      post admin_french_declaration_requirement_no_match_path(uuid(other))

      list = lists_of(other).sole
      expect(list).to have_attributes(match_type: 'NoMatch', evidence_types: [])
      follow_redirect!
      expect(response.parsed_body.text).to include("Aucun justificatif français n'y répond")
      expect(response.parsed_body.css("form[action='#{admin_french_declaration_requirement_evidence_types_path(uuid(other))}']")).to be_empty

      get admin_french_declaration_requirement_path(uuid(test_requirement))
      expect(response.parsed_body.css("input[value='#{other}']")).to be_empty

      delete admin_french_declaration_requirement_no_match_path(uuid(other))
      expect(Declared::Requirement.find_by(identifier: other)).to be_nil
    end

    it 'is refused where evidence already answers' do
      expect { post admin_french_declaration_requirement_no_match_path(uuid(requirement)) }.not_to change(Declared::EvidenceTypeList, :count)
    end
  end

  describe 'procedures' do
    before { stub_code_list(procedures: { 'T1' => 'Bourse' }, procedure_names: { 'T1' => 'Grant' }) }

    def procedure_params(**overrides)
      { procedure: { procedure_code: 'T1', title_en: 'Study grant', title_fr: '', requirements: [requirement, other] }.merge(overrides) }
    end

    it 'declares one under France with the requirements it rests on, shown on each of them' do
      post admin_french_declaration_procedures_path, params: procedure_params

      created = Declared::ReferenceFramework.find_by!("titles->>'EN' = 'Study grant'")
      expect(created).to have_attributes(procedure_code: 'T1', country: 'FR')
      expect(created.requirements.map(&:identifier)).to contain_exactly(requirement, other)

      get admin_french_declaration_requirement_path(uuid(other))
      expect(response.parsed_body.text).to include('Study grant')
    end

    it 'refuses one without an English title' do
      expect { post admin_french_declaration_procedures_path, params: procedure_params(title_en: '') }
        .not_to change(Declared::ReferenceFramework, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.text).to include('Intitulé (anglais) doit être rempli(e)')
    end

    it 'removes one once confirmed' do
      procedure = Declared::ReferenceFramework.find_by!(procedure_code: 'T2')

      delete admin_french_declaration_procedure_path(procedure)
      expect(Declared::ReferenceFramework.exists?(procedure.id)).to be(true)

      delete admin_french_declaration_procedure_path(procedure, confirmed: 1)
      expect(Declared::ReferenceFramework.exists?(procedure.id)).to be(false)
    end

    it 'keeps the test code when its title changes' do
      procedure = Declared::ReferenceFramework.find_by!(procedure_code: 'T2')
      procedure.update!(procedure_code: '00')

      patch admin_french_declaration_procedure_path(procedure), params: procedure_params(procedure_code: '00', title_en: 'Renamed')

      expect(procedure.reload).to have_attributes(procedure_code: '00', titles: include('EN' => 'Renamed'))
    end
  end

  describe 'the provider and the access point' do
    it 'are shown with their identifiers and versions, without a field' do
      get admin_french_declaration_parties_path

      expect(response.parsed_body.text).to include('13002526500013', 'AP_FR_01', 'oots-edm:v1.2, oots-edm:v2.0')
      expect(response.parsed_body.css('input[type=text], textarea')).to be_empty
    end
  end

  describe 'the comparison' do
    it 'is launched in the background by an administrator' do
      expect { post admin_french_declaration_comparison_path }.to have_enqueued_job(CompareDeclarationJob)
    end
  end
end
