require 'rails_helper'

# Read against the Evidence Broker's acceptance catalogue, where France
# publishes, among others, `T1` on `Proof of enrolment in academic tertiary
# education` and `00` on the test requirement. What a submission carries is the
# job's to prove; here it is enqueued, or not.
RSpec.describe 'Admin::Declaration::Procedures' do
  let(:catalogue) { common_services_answer('eb_requirements_catalogue').first }
  let(:test_procedure) { '92c27c13-5c49-439b-a334-683d736a0cb7' }
  let(:t1) { '4037fb4d-a38f-4b81-9eb1-063411acc446' }
  let(:test_requirement) { requirement_named('(TEST) Test Requirement') }
  let(:enrolment) { requirement_named('Proof of enrolment in academic tertiary education') }
  let(:birth) { requirement_named('Proof of birth') }
  let(:valid) { { procedure_code: '00', title_en: 'Test procedure', title_fr: '', requirements: [test_requirement] } }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  before do
    sign_in_as_administrator
    stub_code_list(procedures: { 'T1' => CodeListStubs::STUDY_FINANCING_LABEL },
      procedure_names: { 'T1' => CodeListStubs::STUDY_FINANCING_NAME })
    stub_directory_resolution
    stub_directory_signature
    stub_directory_body('eb', 'requirements-by-procedure', catalogue)
    allow(Rails).to receive(:cache).and_return(cache)
    allow(DomibusClient).to receive(:new)
  end

  def requirement_named(name)
    Nokogiri::XML(catalogue).xpath("//sdg:Requirement[sdg:Name='#{name}']/sdg:Identifier", 'sdg' => 'http://data.europa.eu/p4s').text
  end

  def page = response.parsed_body

  def cards = page.css('.fr-card')

  def card(code) = cards.find { |found| found.at_css('.fr-card__title').text.strip[/\A\S+/] == code }

  def form = page.at_css('form[action*="demarches"]')

  def checked = form.css("input[name='procedure[requirements][]'][checked]").pluck('value')

  def code_options = form.css('#procedure_procedure_code-list [role="option"]')

  def code_option(code) = code_options.find { |option| option['data-value'] == code }

  def titles = JSON.parse(form['data-procedure-titles-titles-value'])

  describe 'GET /admin/declaration/demarches' do
    # CA2 of OOTS-440.
    it 'shows one card per French procedure declaration, named by its code, with its titles and requirements' do
      get admin_declaration_procedures_path

      expect(response).to have_http_status(:ok)
      expect(card('T1').text).to include(CodeListStubs::STUDY_FINANCING_LABEL.truncate(ProcedureComponent::MAX_LABEL),
        'Proof of enrolment in academic tertiary education')
      expect(card('00').at_css('.fr-card__title').text.strip).to eq('00')
      expect(card('00').text).to include('Test - FR - MS Procedure', '(TEST) Test Requirement')
      expect(card('V2').css('li').size).to eq(5)
      expect(cards.map { |found| found.at_css('.fr-card__title').text.strip[/\A\S+/] }).to eq(%w[00 T1 T2 U2 V1 V2 V4 W1])
    end

    it 'narrows the cards with a search field, beside their tally' do
      get admin_declaration_procedures_path

      expect(page.at_css('#recherche-demarche-francaise')['data-filter-entries-value']).to eq('#demarches-francaises > *')
      expect(page.css('#demarches-francaises > *').size).to eq(8)
      expect(page.at_css('#decompte-demarches-francaises').text).to eq('8 démarches')
      expect(page.at_css('#aucune-demarche-francaise')['hidden']).not_to be_nil
    end

    # CA3 of OOTS-440.
    it 'says so when France declares no procedure' do
      stub_directory_body('eb', 'requirements-by-procedure', catalogue.gsub('<sdg:AdminUnitLevel1>FR<', '<sdg:AdminUnitLevel1>LU<'))

      get admin_declaration_procedures_path

      expect(cards).to be_empty
      expect(page.css('main').text).to include('La France ne déclare aucune démarche.')
    end

    # CA4 of OOTS-440.
    it 'offers an administrator to add one and to change each' do
      get admin_declaration_procedures_path

      expect(page.css('a').pluck('href')).to include(new_admin_declaration_procedure_path)
      expect(card('T1').css('a').pluck('href')).to eq([edit_admin_declaration_procedure_path(t1)])
    end

    # CA18 of OOTS-440.
    it 'says where the last submission of an evidence type stands, as the list of requirements does' do
      create(:lcm_submission, :preparing, opened_at: 1.minute.ago)

      get admin_declaration_procedures_path

      expect(page.at_css('#etat-soumission').text).to include('Une publication aux annuaires se prépare')
    end

    it 'reads the Evidence Broker past the cache when asked' do
      allow(CommonServicesQuery).to receive(:new).and_call_original

      get admin_declaration_procedures_path(relue: 1)

      expect(CommonServicesQuery).to have_received(:new).with(CommonServicesInstance::EVIDENCE_BROKER, fresh: true)
    end

    # CA20 of OOTS-440.
    it 'stands in English when English was chosen' do
      cookies[:locale] = 'en'
      get admin_declaration_procedures_path

      expect(page.css('h1').text).to include('French procedures')
      expect(card('00').text).to include('English title:')
    end
  end

  describe 'GET …/demarches/new' do
    # CA5 and CA6 of OOTS-440.
    it 'opens an empty form asking for the code, the two titles and the requirements, and nothing else' do
      get new_admin_declaration_procedure_path

      expect(response).to have_http_status(:ok)
      names = form.css('input, select, textarea').pluck('name').compact.uniq - %w[authenticity_token _method commit]
      expect(names).to contain_exactly('procedure[procedure_code]', 'procedure[title_en]', 'procedure[title_fr]', 'procedure[requirements][]')
      expect(code_options.pluck('data-value')).to eq(%w[00 T1])
      expect(form.at_css('select')).to be_nil
      expect(form.css("input[name='procedure[requirements][]']").size).to eq(53)
      expect(checked).to be_empty
    end

    # RG3 and RG8 of OOTS-489.
    it 'offers each code in bold with its whole name, and says the text the field shows once it is chosen' do
      get new_admin_declaration_procedure_path

      expect(code_option('T1').at_css('.combobox__code').text).to eq('T1')
      expect(code_option('T1').text).to include(CodeListStubs::STUDY_FINANCING_LABEL)
      expect(code_option('T1')['data-label']).to eq("T1 — #{CodeListStubs::STUDY_FINANCING_LABEL}")
      expect(code_option('00')['data-label']).to eq("00 — Démarche d'essai")
    end

    # RG18, RG21, RG24 and RG25 of OOTS-489.
    it 'frames the requirements with the field that filters them, a tally of the catalogue, and the count of those ticked for screen readers' do
      get new_admin_declaration_procedure_path

      frame = form.at_css('fieldset.requirements-frame')
      expect(frame.at_css('legend').text).to eq('Exigences de la démarche *')
      expect(frame.at_css('input[type="search"]')['placeholder']).to eq('Filtrer les exigences')
      expect(frame.at_css('#decompte-exigences-demarche').text).to eq('53 exigences')
      expect(frame.at_css('#decompte-exigences-demarche')['aria-live']).to eq('polite')
      expect(JSON.parse(frame.at_css('#decompte-exigences-demarche')['data-tally'])['other']).to eq('COUNT exigences sur 53')
      expect(frame.at_css('.fr-sr-only[aria-live]').text).to eq('Aucune exigence choisie')
      expect(frame.at_css('#aucune-exigence-de-la-demarche').text).to include("Les noms viennent de l'annuaire européen")
    end

    # CA32 of OOTS-489.
    it 'says what the code is under its label' do
      get new_admin_declaration_procedure_path

      expect(form.at_css('label[for="procedure_procedure_code"]').text.squish).to eq(
        "Code de démarche * Le code de la démarche européenne à laquelle elle correspond, ou 00 pour une démarche d'essai.",
      )
    end

    # RG14 of OOTS-489: both languages, whichever the reader chose.
    it 'hands the browser the two titles the list gives each code, and none for 00' do
      cookies[:locale] = 'en'
      get new_admin_declaration_procedure_path

      expect(titles).to eq('T1' => { 'en' => CodeListStubs::STUDY_FINANCING_NAME, 'fr' => CodeListStubs::STUDY_FINANCING_LABEL })
      expect(code_option('T1').text).to include(CodeListStubs::STUDY_FINANCING_NAME)
    end
  end

  describe 'GET …/demarches/:id/edit' do
    # CA5 of OOTS-440.
    it 'fills the form with what the Evidence Broker publishes of the declaration' do
      get edit_admin_declaration_procedure_path(t1)

      expect(form.at_css('input[name="procedure[procedure_code]"]')['value']).to eq('T1')
      expect(form.at_css('#procedure_procedure_code')['value']).to eq("T1 — #{CodeListStubs::STUDY_FINANCING_LABEL}")
      expect(form.at_css('#procedure_title_en')['value']).to start_with('Applying for a tertiary education')
      expect(form.at_css('#procedure_title_fr')['value']).to be_nil
      expect(checked).to eq([enrolment])
    end

    it 'ticks every requirement a declaration rests on, and says how many to screen readers' do
      get edit_admin_declaration_procedure_path('dcdb1f4a-79b1-4478-85ca-4f4a691a3755')

      expect(checked.size).to eq(5)
      expect(form.at_css('.requirements-frame .fr-sr-only[aria-live]').text).to eq('5 exigences choisies')
    end

    it 'offers the published code alone beside 00 when the list of procedures cannot be read' do
      stub_request(:get, CodeListClient::PROCEDURES).to_return(status: 503)

      get edit_admin_declaration_procedure_path('dcdb1f4a-79b1-4478-85ca-4f4a691a3755')

      expect(code_options.pluck('data-value')).to eq(%w[00 V2])
      expect(code_option('V2').text).to eq('V2')
      expect(form.at_css('#procedure_procedure_code')['value']).to eq('V2')
      expect(titles).to be_empty
    end

    it 'answers 404 for a declaration France does not publish' do
      get edit_admin_declaration_procedure_path('ffffffff-0000-4000-8000-000000000000')

      expect(response).to have_http_status(:not_found)
    end

    it 'ignores the draft of an evidence type' do
      submission = create(:lcm_submission)
      PublicationDraft.keep(submission, path: '/', attributes: { 'titles' => { 'EN' => 'Typed before' } })

      get edit_admin_declaration_procedure_path(t1, brouillon: submission.id)

      expect(response).to have_http_status(:ok)
      expect(checked).to eq([enrolment])
    end

    it 'fills the form again with what was typed, when a refusal brings the administrator back' do
      submission = create(:lcm_submission, origin: LcmSubmission::PROCEDURE)
      PublicationDraft.keep(submission, path: '/', attributes: valid.merge(title_en: 'Typed before').stringify_keys)

      get edit_admin_declaration_procedure_path(t1, brouillon: submission.id)

      expect(form.at_css('#procedure_title_en')['value']).to eq('Typed before')
      expect(checked).to eq([test_requirement])
    end
  end

  describe 'POST …/demarches' do
    # CA8 of OOTS-440.
    it 'refuses a form without code, English title or requirement, naming each field, and submits nothing' do
      post admin_declaration_procedures_path, params: { procedure: valid.merge(procedure_code: '', title_en: '', title_fr: 'Essai', requirements: []) }

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.css('.fr-error-text').text).to include('Code de démarche', 'Intitulé en anglais', 'Exigences de la démarche')
      expect(page.at_css('.combobox.fr-select-group--error .fr-error-text').text).to include('Code de démarche')
      expect(form.at_css('fieldset.requirements-frame.fr-fieldset--error > *:last-child').text).to include('Exigences de la démarche')
      expect(form.at_css('#procedure_title_fr')['value']).to eq('Essai')
      expect(LcmSubmission.count).to eq(0)
      expect(PublishRevisionJob).not_to have_been_enqueued
    end

    it 'refuses a code the form did not offer' do
      post admin_declaration_procedures_path, params: { procedure: valid.merge(procedure_code: 'Z9') }

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.css('.fr-error-text').text).to include('Code de démarche')
      expect(PublishRevisionJob).not_to have_been_enqueued
    end

    it 'refuses a requirement the form did not offer' do
      post admin_declaration_procedures_path, params: { procedure: valid.merge(requirements: ['https://sr.oots.tech.ec.europa.eu/requirements/x']) }

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.css('.fr-error-text').text).to include('Exigences de la démarche')
      expect(PublishRevisionJob).not_to have_been_enqueued
    end

    # CA13 of OOTS-440.
    it 'opens a submission of a procedure and sends the administrator to its page, which leads back to the procedures' do
      post admin_declaration_procedures_path, params: { procedure: valid.merge(requirements: [test_requirement, birth]) }

      submission = LcmSubmission.sole
      expect(submission).to have_attributes(state: 'preparing', origin: 'procedure')
      expect(response).to redirect_to(admin_declaration_submission_path(submission))
      expect(PublishRevisionJob).to have_been_enqueued.with(submission,
        { procedure_code: '00', titles: { 'EN' => 'Test procedure', 'FR' => '' }, requirements: [test_requirement, birth] }, {})

      follow_redirect!
      expect(page.css('main a').pluck('href')).to include(admin_declaration_procedures_path)
    end

    # CA14 of OOTS-440.
    it 'shows the form again with what was typed while the submission of an evidence type waits, and opens nothing' do
      create(:lcm_submission, opened_at: 1.minute.ago)

      post admin_declaration_procedures_path, params: { procedure: valid }

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.css('.fr-alert').text).to include('Une publication aux annuaires est en cours')
      expect(form.at_css('#procedure_title_en')['value']).to eq('Test procedure')
      expect(LcmSubmission.count).to eq(1)
    end
  end

  describe 'PATCH …/demarches/:id' do
    it 'enqueues the change of the published declaration' do
      patch admin_declaration_procedure_path(t1), params: { procedure: valid.merge(procedure_code: 'T1') }

      expect(PublishRevisionJob).to have_been_enqueued.with(LcmSubmission.sole, anything, { procedure_id: t1 })
    end

    it 'sends the administrator to the page of the submission, keeping what was typed for the edit form' do
      patch admin_declaration_procedure_path(t1), params: { procedure: valid.merge(procedure_code: 'T1') }

      submission = LcmSubmission.sole
      expect(response).to redirect_to(admin_declaration_submission_path(submission))
      expect(PublicationDraft.find(submission).path).to eq(edit_admin_declaration_procedure_path(t1, brouillon: submission.id))
    end

    it 'refuses a form without English title, showing the edit form again with what was typed' do
      patch admin_declaration_procedure_path(t1), params: { procedure: valid.merge(procedure_code: 'T1', title_en: '', title_fr: 'Essai') }

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.css('.fr-error-text').text).to include('Intitulé en anglais')
      expect(form['action']).to eq(admin_declaration_procedure_path(t1))
      expect(form.at_css('#procedure_title_fr')['value']).to eq('Essai')
      expect(PublishRevisionJob).not_to have_been_enqueued
    end
  end

  # CA15 of OOTS-440.
  describe 'the outcome of a procedure saved' do
    before { post admin_declaration_procedures_path, params: { procedure: valid } }

    let(:submission) { LcmSubmission.sole }

    it 'comes back to the form, filled and naming the directory, when the job could send nothing' do
      submission.abandon!(:common_services_refused, ['Evidence Broker : injoignable'])

      get admin_declaration_submission_path(submission)
      expect(response).to redirect_to(new_admin_declaration_procedure_path(brouillon: submission.id))
      follow_redirect!

      expect(page.at_css('#etat-soumission').text).to include("L'annuaire a refusé", 'Evidence Broker : injoignable')
      expect(form.at_css('#procedure_title_en')['value']).to eq('Test procedure')
    end

    it 'comes back to the list of procedures with the same alert once what was typed is lost' do
      submission.abandon!(:common_services_refused, ['Evidence Broker : injoignable'])
      cache.clear

      get admin_declaration_submission_path(submission)
      expect(response).to redirect_to(admin_declaration_procedures_path(relue: 1))
      follow_redirect!

      expect(page.at_css('#etat-soumission').text).to include('Evidence Broker : injoignable')
    end

    # CA16 of OOTS-440.
    it 'comes back to the list of procedures on a success' do
      submission.prepared!(request_id: 'urn:uuid:aaaaaaaa-0000-4000-8000-000000000001', header: '<h/>', message: '<m/>', sent_at: Time.current)
      submission.settle!(LcmSubmission::SUCCEEDED)

      get admin_declaration_submission_path(submission)
      expect(response).to redirect_to(admin_declaration_procedures_path(relue: 1))
      follow_redirect!

      expect(page.at_css('#etat-soumission').text).to include('La publication aux annuaires a réussi')
    end
  end

  # CA19 of OOTS-440.
  context 'with an agent nobody named administrator' do
    before do
      reset!
      sign_in(email: 'autre.agent@numerique.gouv.fr')
    end

    it 'shows the list without any action' do
      get admin_declaration_procedures_path

      expect(response).to have_http_status(:ok)
      expect(cards).not_to be_empty
      expect(page.css('main a').pluck('href')).not_to include(new_admin_declaration_procedure_path, edit_admin_declaration_procedure_path(t1))
    end

    it 'refuses the forms and their sending, and submits nothing' do
      get new_admin_declaration_procedure_path
      expect(response).to redirect_to(admin_restricted_access_path)

      get edit_admin_declaration_procedure_path(t1)
      expect(response).to redirect_to(admin_restricted_access_path)

      post admin_declaration_procedures_path, params: { procedure: valid }
      expect(response).to redirect_to(admin_restricted_access_path)
      expect(PublishRevisionJob).not_to have_been_enqueued
    end
  end
end
