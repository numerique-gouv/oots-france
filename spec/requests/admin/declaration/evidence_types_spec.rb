require 'rails_helper'

# Read against what the Evidence Broker and the Data Service Directory really
# answer in acceptance: France publishes `FR - Test Evidence Type` for the test
# requirement, under one data service in JSON and PDF, and nothing for
# `Proof of birth`. What a submission carries is the organizer's to prove; here
# it is doubled, and asked or not.
RSpec.describe 'Admin::Declaration::EvidenceTypes' do
  let(:published) { '00000000-0000-0000-0000-000000000000' }
  let(:tested_type) { '869a6748-bfc5-4de6-a0b4-ec0420f6b6a4' }
  let(:classification) { "https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/#{tested_type}" }
  let(:undeclared) { proof_of_birth.split('/').last }
  let(:proof_of_birth) do
    Nokogiri::XML(common_services_answer('eb_requirements_catalogue').first)
      .xpath('//sdg:Requirement[sdg:Name="Proof of birth"]/sdg:Identifier', 'sdg' => 'http://data.europa.eu/p4s').text
  end
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:valid) do
    { title_en: 'Birth certificate', title_fr: 'Acte de naissance', description_en: '', description_fr: '',
      formats: ['application/pdf'], level_of_assurance: 'Substantial' }
  end
  let(:submission) { create(:lcm_submission) }
  let(:published_outcome) { Interactor::Context.new(submission:) }

  before do
    sign_in_as_administrator
    stub_code_list
    stub_directory_resolution
    stub_directory_body('eb', 'requirements-by-procedure', *common_services_answer('eb_requirements_catalogue'))
    stub_directory('eb', 'evidence-types-by-requirement', 'eb_requirements_vides')
    stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fr', requirement: a_string_ending_with(published))
    # The one service captured in acceptance publishes another French type:
    # served here for this one, which the capture's signature cannot cover.
    stub_directory_signature
    stub_directory_body('dsd', 'dataservices-by-evidencetype',
      common_services_answer('dsd_data_services_fr_1e4a95b7').first.gsub('4daaf228-43fd-43fc-9148-a416c9a22464', tested_type),
      evidence_type: classification)
    allow(Rails).to receive(:cache).and_return(cache)
    allow(Settings).to receive(:lcm_response_timeout).and_return(60.minutes)
    allow(DeclarationSubmitting::PublishEvidenceType).to receive(:call).and_return(published_outcome)
  end

  def form = response.parsed_body.at_css('form[action*="justificatifs"]')

  def checked(name) = form.css("input[name='evidence_type[#{name}]'][checked], input[name='evidence_type[#{name}][]'][checked]").pluck('value')

  describe 'GET …/justificatifs/new' do
    it 'opens an empty form naming the requirement, with the six fields and nothing else' do
      get new_admin_declaration_requirement_evidence_type_path(undeclared)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.at_css('.fr-text--lead').text).to include('Proof of birth')
      names = form.css('input, textarea').pluck('name').compact.uniq - %w[authenticity_token _method commit]
      expect(names).to contain_exactly('evidence_type[title_en]', 'evidence_type[title_fr]', 'evidence_type[description_en]',
        'evidence_type[description_fr]', 'evidence_type[formats][]', 'evidence_type[level_of_assurance]')
      expect(checked('formats')).to be_empty
    end

    it 'is offered on a requirement France already publishes evidence for, as an alternative' do
      get new_admin_declaration_requirement_evidence_type_path(published)

      expect(response).to have_http_status(:ok)
    end

    it 'is not offered where France declares it issues nothing' do
      stub_directory_body('eb', 'evidence-types-by-requirement', evidence_types_declaring_no_match,
        requirement: a_string_ending_with(published))

      get new_admin_declaration_requirement_evidence_type_path(published)

      expect(response).to have_http_status(:not_found)
    end

    it 'stands in English when English was chosen' do
      cookies[:locale] = 'en'
      get new_admin_declaration_requirement_evidence_type_path(undeclared)

      expect(response.parsed_body.css('h1').text).to include('Add a French evidence type')
      expect(form.text).to include('Name in English', 'Level of assurance')
    end
  end

  describe 'GET …/justificatifs/:id/edit' do
    it 'fills the form with what the directories publish of the type and its service' do
      get edit_admin_declaration_requirement_evidence_type_path(published, tested_type)

      expect(response).to have_http_status(:ok)
      expect(form.at_css('#evidence_type_title_en')['value']).to eq('FR - Test Evidence Type')
      expect(checked('formats')).to contain_exactly('application/json', 'application/pdf')
      expect(checked('level_of_assurance')).to be_present
    end
  end

  it 'fills the form again with what was typed, when a refusal brings the administrator back' do
    EvidenceTypeDraft.keep(submission, path: '/', attributes: valid.merge(title_en: 'Typed before').stringify_keys)

    get edit_admin_declaration_requirement_evidence_type_path(published, tested_type, brouillon: submission.id)

    expect(form.at_css('#evidence_type_title_en')['value']).to eq('Typed before')
  end

  it 'answers 404 for a type France does not publish for the requirement' do
    get edit_admin_declaration_requirement_evidence_type_path(published, 'ffffffff-0000-4000-8000-000000000000')

    expect(response).to have_http_status(:not_found)
  end

  it 'answers 404, and submits nothing, for a type published under two data services' do
    body = common_services_answer('dsd_data_services_fr_1e4a95b7').first.gsub('4daaf228-43fd-43fc-9148-a416c9a22464', tested_type)
    object = body[%r{<rim:RegistryObject .*</rim:RegistryObject>}m]
    stub_directory_body('dsd', 'dataservices-by-evidencetype',
      body.sub(object, object + object.sub(/id="[^"]+"/, 'id="urn:uuid:00000000-0000-4000-8000-000000000099"')
        .sub(%r{<sdg:Identifier>[^<]+</sdg:Identifier>}, '<sdg:Identifier>00000000-0000-4000-8000-000000000098</sdg:Identifier>')),
      evidence_type: classification)

    get edit_admin_declaration_requirement_evidence_type_path(published, tested_type)
    expect(response).to have_http_status(:not_found)

    patch admin_declaration_requirement_evidence_type_path(published, tested_type), params: { evidence_type: valid }
    expect(response).to have_http_status(:not_found)
    expect(DeclarationSubmitting::PublishEvidenceType).not_to have_received(:call)
  end

  it 'comes back from a refusal to the addition form, filled and saying what the Common Services answered' do
    post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid }
    LcmResponse.create!(submission:, received_at: Time.current, status: LcmResponseParser::FAILURE,
      exceptions: [{ 'code' => 'LCM:ERR:0003', 'message' => 'Soumission refusée', 'detail' => 'R-LCM-SUB-S073' }])
    submission.settle!(LcmSubmission::FAILED)

    get admin_declaration_submission_path(submission)
    expect(response).to redirect_to(new_admin_declaration_requirement_evidence_type_path(undeclared, brouillon: submission.id))
    follow_redirect!

    expect(response.parsed_body.at_css('#etat-soumission').text).to include('LCM:ERR:0003 : Soumission refusée', 'R-LCM-SUB-S073')
    expect(form.at_css('#evidence_type_title_en')['value']).to eq('Birth certificate')
  end

  describe 'POST …/justificatifs' do
    it 'refuses a form without an English name, naming the field, and submits nothing' do
      post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid.merge(title_en: '', description_fr: 'a' * 513) }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.css('.fr-error-text').text).to include('Nom en anglais', 'Description en français')
      expect(form.at_css('#evidence_type_title_fr')['value']).to eq('Acte de naissance')
      expect(DeclarationSubmitting::PublishEvidenceType).not_to have_received(:call)
    end

    it 'refuses JSON alone, naming the rule' do
      post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid.merge(formats: ['application/json']) }

      expect(response.parsed_body.css('.fr-error-text').text).to include('R-DSD-SUB_RF-C040')
      expect(DeclarationSubmitting::PublishEvidenceType).not_to have_received(:call)
    end

    it 'submits the new type for the requirement, then sends the administrator to wait' do
      post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid.merge(formats: %w[application/json application/pdf]) }

      expect(DeclarationSubmitting::PublishEvidenceType).to have_received(:call)
        .with(wording: include(titles: { 'EN' => 'Birth certificate', 'FR' => 'Acte de naissance' }), requirement_id: proof_of_birth)
      expect(response).to redirect_to(admin_declaration_submission_path(submission))
    end

    context 'when nothing could leave' do
      let(:published_outcome) do
        Interactor::Context.new.tap do |context|
          context.fail!(error: { key: :common_services_refused, errors: ['Evidence Broker : injoignable'] })
        rescue Interactor::Failure
          nil
        end
      end

      it 'shows the form again with what was typed, and an alert naming the directory' do
        post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.css('.fr-alert').text).to include("L'annuaire a refusé", 'Evidence Broker : injoignable')
        expect(form.at_css('#evidence_type_title_en')['value']).to eq('Birth certificate')
      end
    end

    context 'when the gateway refuses the submission' do
      let(:submission) { create(:lcm_submission, state: LcmSubmission::NOT_SENT, refusal: 'EBMS:0003 Receiver party could not be found') }

      it 'shows the form again at once, with the refusal' do
        post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.css('.fr-alert').text).to include('rien n’est parti').or include("rien n'est parti")
        expect(response.parsed_body.css('.fr-alert').text).to include('EBMS:0003')
      end
    end
  end

  describe 'PATCH …/justificatifs/:id on a service publishing JSON with its data model' do
    before do
      body = common_services_answer('dsd_data_services_fr_1e4a95b7').first.gsub('4daaf228-43fd-43fc-9148-a416c9a22464', tested_type)
      modelled = '<sdg:DistributedAs><sdg:Format>application/json</sdg:Format>' \
                 '<sdg:ConformsTo>https://sr.oots.tech.ec.europa.eu/datamodels/x</sdg:ConformsTo></sdg:DistributedAs>'
      distributed = %r{<sdg:DistributedAs>.*?</sdg:DistributedAs>}m
      body = body.sub(distributed, 'MODELE').gsub(distributed, '').sub('MODELE', modelled)
      stub_directory_body('dsd', 'dataservices-by-evidencetype', body, evidence_type: classification)
    end

    it 'accepts JSON alone, the service already naming its data model' do
      patch admin_declaration_requirement_evidence_type_path(published, tested_type), params: { evidence_type: valid.merge(formats: ['application/json']) }

      expect(DeclarationSubmitting::PublishEvidenceType).to have_received(:call)
    end

    it 'refuses to withdraw that format, and submits nothing' do
      patch admin_declaration_requirement_evidence_type_path(published, tested_type), params: { evidence_type: valid }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.css('.fr-error-text').text).to include('application/json')
      expect(DeclarationSubmitting::PublishEvidenceType).not_to have_received(:call)
    end
  end

  describe 'PATCH …/justificatifs/:id' do
    it 'submits the change of the published type' do
      patch admin_declaration_requirement_evidence_type_path(published, tested_type), params: { evidence_type: valid }

      expect(DeclarationSubmitting::PublishEvidenceType).to have_received(:call).with(wording: anything, classification:)
      expect(response).to redirect_to(admin_declaration_submission_path(submission))
    end
  end

  context 'with an agent nobody named administrator' do
    before do
      reset!
      sign_in(email: 'autre.agent@numerique.gouv.fr')
    end

    it 'refuses the form and its sending, and submits nothing' do
      get new_admin_declaration_requirement_evidence_type_path(undeclared)
      expect(response).to redirect_to(admin_restricted_access_path)

      post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid }
      expect(response).to redirect_to(admin_restricted_access_path)
      expect(DeclarationSubmitting::PublishEvidenceType).not_to have_received(:call)
    end
  end

  context 'with a deployment querying another country by default' do
    before { allow(Settings).to receive(:common_services_country_code).and_return('DE') }

    it 'offers no form' do
      get new_admin_declaration_requirement_evidence_type_path(undeclared)

      expect(response).to have_http_status(:not_found)
    end
  end
end
