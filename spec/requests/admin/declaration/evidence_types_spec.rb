require 'rails_helper'

# Read against what the Evidence Broker and the Data Service Directory really
# answer in acceptance: France publishes `FR - Test Evidence Type` for the test
# requirement, under one data service in JSON and PDF, and nothing for
# `Proof of birth`. What a submission carries is the job's to prove; here it is
# enqueued, or not.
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
  let(:submission) { create(:lcm_submission, origin: LcmSubmission::EVIDENCE_TYPE) }

  before do
    sign_in_as_administrator
    stub_code_list
    stub_directory_resolution
    stub_directory_body('eb', 'requirements-by-procedure', *common_services_answer('eb_requirements_catalogue'))
    stub_directory('eb', 'evidence-types-by-requirement', 'eb_requirements_empty')
    stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fr', requirement: a_string_ending_with(published))
    # The one service captured in acceptance publishes another French type:
    # served here for this one, which the capture's signature cannot cover.
    stub_directory_signature
    stub_directory_body('dsd', 'dataservices-by-evidencetype',
      common_services_answer('dsd_data_services_fr_1e4a95b7').first.gsub('4daaf228-43fd-43fc-9148-a416c9a22464', tested_type),
      evidence_type: classification)
    allow(Rails).to receive(:cache).and_return(cache)
    allow(DomibusClient).to receive(:new)
    allow(Directories::FrenchDeclaration).to receive(:new).and_call_original
  end

  def form = response.parsed_body.at_css('form[action*="justificatifs"]')

  def checked(name) = form.css("input[name='evidence_type[#{name}]'][checked], input[name='evidence_type[#{name}][]'][checked]").pluck('value')

  describe 'GET …/justificatifs/new' do
    it 'opens an empty form naming the requirement, offering first the type France publishes, then the six fields of a new one' do
      get new_admin_declaration_requirement_evidence_type_path(undeclared)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.at_css('.fr-text--lead').text).to include('Proof of birth')
      names = form.css('input, textarea').pluck('name').compact.uniq - %w[authenticity_token _method commit]
      expect(names).to contain_exactly('evidence_type[choice]', 'evidence_type[reused]', 'evidence_type[title_en]', 'evidence_type[title_fr]',
        'evidence_type[description_en]', 'evidence_type[description_fr]', 'evidence_type[formats][]', 'evidence_type[level_of_assurance]')
      expect(checked('choice')).to eq(['reuse'])
      expect(checked('formats')).to be_empty
    end

    # CA1 of OOTS-488.
    it 'offers each type France publishes once, by name' do
      get new_admin_declaration_requirement_evidence_type_path(undeclared)

      options = form.css('[role="option"]')
      expect(options.map { |option| [option['data-value'], option.text.strip] }).to eq([[classification, 'FR - Test Evidence Type']])
      expect(form.text).not_to include('Non proposé')
    end

    # CA6 of OOTS-488: the one type France publishes is alone in the combination of this requirement.
    it 'offers no published type to the requirement it alone meets, and only the fields of a new one' do
      get new_admin_declaration_requirement_evidence_type_path(published)

      expect(response).to have_http_status(:ok)
      expect(form.css('[role="option"], input[name="evidence_type[choice]"]')).to be_empty
      expect(form.at_css('#evidence_type_title_en')).to be_present
    end

    it 'is not offered where France declares it issues nothing' do
      stub_directory_body('eb', 'evidence-types-by-requirement', evidence_types_declaring_no_match,
        requirement: a_string_ending_with(published))

      get new_admin_declaration_requirement_evidence_type_path(published)

      expect(response).to have_http_status(:not_found)
    end

    # CA6 of OOTS-488, beside a combination of two types.
    context 'when the requirement also calls on the type beside another' do
      before do
        body = common_services_answer('eb_evidence_types_fr').first
        list = body[%r{<sdg:EvidenceTypeList>.*?</sdg:EvidenceTypeList>}m]
        type = list[%r{<sdg:EvidenceType>.*?</sdg:EvidenceType>}m]
        other = type.sub(tested_type, 'aaaaaaaa-0000-4000-8000-000000000001').sub('FR - Test Evidence Type', 'FR - Other evidence')
        pair = list.sub(type, type + other)
          .sub(%r{<sdg:Identifier>[^<]+</sdg:Identifier>}, '<sdg:Identifier>bbbbbbbb-0000-4000-8000-000000000002</sdg:Identifier>')
        stub_directory_body('eb', 'evidence-types-by-requirement', body.sub(list, list + pair), requirement: a_string_ending_with(published))
      end

      it 'offers the other type, and says why the one alone is not offered' do
        get new_admin_declaration_requirement_evidence_type_path(published)

        expect(form.css('[role="option"]').map { |option| option.text.strip }).to eq(['FR - Other evidence'])
        expect(form.at_css('.fr-hint-text.fr-mt-1w').text.squish)
          .to eq('Non proposé : FR - Test Evidence Type, déjà seul dans une combinaison de cette exigence.')
      end
    end

    # CA9 of OOTS-488: the refusal brings the administrator back with the choice made.
    it 'fills the form again with the type taken up, when a refusal brings the administrator back' do
      PublicationDraft.keep(submission, path: '/', attributes: { 'choice' => 'reuse', 'reused' => classification })

      get new_admin_declaration_requirement_evidence_type_path(undeclared, brouillon: submission.id)

      expect(checked('choice')).to eq(['reuse'])
      expect(form.at_css('input[type="hidden"][name="evidence_type[reused]"]')['value']).to eq(classification)
      expect(form.at_css('#evidence_type_reused')['value']).to eq('FR - Test Evidence Type')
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
    PublicationDraft.keep(submission, path: '/', attributes: valid.merge(title_en: 'Typed before').stringify_keys)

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
    expect(PublishRevisionJob).not_to have_been_enqueued
  end

  it 'comes back from a refusal to the addition form, filled and saying what the Common Services answered' do
    post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid }
    submission = LcmSubmission.sole
    submission.prepared!(request_id: 'urn:uuid:aaaaaaaa-0000-4000-8000-000000000001', header: '<eb:Messaging/>',
      message: '<lcm:SubmitObjectsRequest/>', sent_at: Time.current)
    LcmResponse.create!(submission:, received_at: Time.current, status: LcmResponseParser::FAILURE,
      exceptions: [{ 'code' => 'LCM:ERR:0003', 'message' => 'Soumission refusée', 'detail' => 'R-LCM-SUB-S073' }])
    submission.settle!(LcmSubmission::FAILED)

    get admin_declaration_submission_path(submission)
    expect(response).to redirect_to(new_admin_declaration_requirement_evidence_type_path(undeclared, brouillon: submission.id))
    follow_redirect!

    expect(response.parsed_body.at_css('#etat-soumission').text).to include('LCM:ERR:0003 : Soumission refusée', 'R-LCM-SUB-S073')
    expect(form.at_css('#evidence_type_title_en')['value']).to eq('Birth certificate')
  end

  # RG7 of OOTS-397: what kept the message from leaving brings the administrator
  # back like a refusal of the Common Services.
  it 'comes back to the addition form, filled and naming the directory, when the job could send nothing' do
    post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid }
    LcmSubmission.sole.abandon!(:common_services_refused, ['Evidence Broker : injoignable'])

    get admin_declaration_submission_path(LcmSubmission.sole)
    follow_redirect!

    expect(response.parsed_body.at_css('#etat-soumission').text).to include("L'annuaire a refusé", 'Evidence Broker : injoignable')
    expect(form.at_css('#evidence_type_title_en')['value']).to eq('Birth certificate')
  end

  describe 'POST …/justificatifs' do
    it 'refuses a form without an English name, naming the field, and submits nothing' do
      post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid.merge(title_en: '', description_fr: 'a' * 513) }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.css('.fr-error-text').text).to include('Nom en anglais', 'Description en français')
      expect(form.at_css('#evidence_type_title_fr')['value']).to eq('Acte de naissance')
      expect(PublishRevisionJob).not_to have_been_enqueued
    end

    it 'refuses JSON alone, naming the rule' do
      post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid.merge(formats: ['application/json']) }

      expect(response.parsed_body.css('.fr-error-text').text).to include('R-DSD-SUB_RF-C040')
      expect(PublishRevisionJob).not_to have_been_enqueued
    end

    # CA2 of OOTS-488: what the message carries is `Declaration::Revision#reuse`'s to prove.
    it 'opens a submission taking up the type chosen, nothing typed being needed' do
      post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: { choice: 'reuse', reused: classification } }

      expect(response).to redirect_to(admin_declaration_submission_path(LcmSubmission.sole))
      expect(PublishRevisionJob).to have_been_enqueued
        .with(LcmSubmission.sole, {}, { requirement_id: proof_of_birth, reused: classification, reused_name: 'FR - Test Evidence Type' })
    end

    it 'refuses a type France does not offer here, naming the field, and submits nothing' do
      post admin_declaration_requirement_evidence_types_path(published), params: { evidence_type: { choice: 'reuse', reused: classification } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.css('.fr-alert').text).to include('Justificatif déjà publié')
      expect(PublishRevisionJob).not_to have_been_enqueued
    end

    it 'refuses taking up nothing, under the field' do
      post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: { choice: 'reuse', reused: '' } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(form.css('.fr-select-group--error .fr-error-text').text).to include('Justificatif déjà publié')
      expect(checked('choice')).to eq(['reuse'])
    end

    # CA11 of OOTS-488.
    it 'adds a new type when that is the choice, whatever type was chosen before' do
      post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid.merge(choice: 'create', reused: classification) }

      expect(PublishRevisionJob).to have_been_enqueued
        .with(LcmSubmission.sole, include(titles: include('EN' => 'Birth certificate')), { requirement_id: proof_of_birth })
    end

    # RG2 of OOTS-397: the reading past the cache and the submission are the job's.
    it 'opens a submission and sends the administrator to its page at once, having read no catalogue nor sent anything' do
      post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid.merge(formats: %w[application/json application/pdf]) }

      submission = LcmSubmission.sole
      expect(submission).to be_preparing
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(admin_declaration_submission_path(submission))
      expect(PublishRevisionJob).to have_been_enqueued
        .with(submission, include(titles: { 'EN' => 'Birth certificate', 'FR' => 'Acte de naissance' }), { requirement_id: proof_of_birth })
      expect(Directories::FrenchDeclaration).not_to have_received(:new).with(no_args)
      expect(DomibusClient).not_to have_received(:new)
    end

    # RG8 of OOTS-397.
    context 'when another submission prepares' do
      before { create(:lcm_submission, :preparing, opened_at: 1.minute.ago) }

      it 'shows the form again with what was typed, opens no second submission and enqueues nothing' do
        post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.css('.fr-alert').text).to include('Une publication aux annuaires est en cours')
        expect(form.at_css('#evidence_type_title_en')['value']).to eq('Birth certificate')
        expect(LcmSubmission.count).to eq(1)
        expect(PublishRevisionJob).not_to have_been_enqueued
      end
    end

    # RG9 of OOTS-397.
    it 'accepts another once the one preparing is past its deadline' do
      create(:lcm_submission, :preparing, opened_at: 61.minutes.ago)

      post admin_declaration_requirement_evidence_types_path(undeclared), params: { evidence_type: valid }

      expect(response).to have_http_status(:see_other)
      expect(LcmSubmission.count).to eq(2)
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

      expect(PublishRevisionJob).to have_been_enqueued
    end

    it 'refuses to withdraw that format, and submits nothing' do
      patch admin_declaration_requirement_evidence_type_path(published, tested_type), params: { evidence_type: valid }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.css('.fr-error-text').text).to include('application/json')
      expect(PublishRevisionJob).not_to have_been_enqueued
    end
  end

  describe 'PATCH …/justificatifs/:id' do
    it 'enqueues the change of the published type' do
      patch admin_declaration_requirement_evidence_type_path(published, tested_type), params: { evidence_type: valid }

      expect(PublishRevisionJob).to have_been_enqueued.with(LcmSubmission.sole, anything, { classification: })
      expect(response).to redirect_to(admin_declaration_submission_path(LcmSubmission.sole))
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
      expect(PublishRevisionJob).not_to have_been_enqueued
    end
  end
end
