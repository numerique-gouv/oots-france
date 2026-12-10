require 'rails_helper'

RSpec.describe 'Admin::Declaration::Submissions' do
  let(:submission) { create(:lcm_submission, sent_at: 1.minute.ago) }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:form_path) { '/admin/declaration/exigences/aaaa/justificatifs/new?brouillon=1' }

  before do
    sign_in_as_administrator
    allow(Rails).to receive(:cache).and_return(cache)
    EvidenceTypeDraft.keep(submission, path: form_path, attributes: { 'title_en' => 'Birth certificate' })
  end

  def fail_with(*exceptions)
    LcmResponse.create!(submission:, received_at: Time.current, status: LcmResponseParser::FAILURE, exceptions:)
    submission.settle!(LcmSubmission::FAILED)
  end

  # The list, where the redirect lands: it says the outcome above the listing,
  # which no example here asks for.
  def landed_status
    follow_redirect!
    response.parsed_body.at_css('#etat-soumission')
  end

  # RG4 and RG5 of OOTS-397: the page says where the sending stands, and holds
  # the administrator back no longer.
  it 'waits for the answer while it has not come within the deadline, with a way back to the list' do
    get admin_declaration_submission_path(submission)

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css('meta[http-equiv="refresh"]')['content']).to eq('5')
    expect(response.parsed_body.css('h1').text).to include('Publication aux annuaires en cours')
    expect(response.parsed_body.at_css('[role="status"]').text).to include('attend leur')
    expect(response.parsed_body.css('main a').pluck('href')).to eq([admin_declaration_requirements_path])
    expect(response.parsed_body.css('main button, main form')).to be_empty
  end

  it 'says that it prepares while the job reads the directories' do
    preparing = create(:lcm_submission, :preparing)

    get admin_declaration_submission_path(preparing)

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css('[role="status"]').text).to include('Les annuaires sont relus')
    expect(response.parsed_body.css('main a').pluck('href')).to eq([admin_declaration_requirements_path])
  end

  it 'goes back to the form typed once a submission still preparing is past its deadline, nothing having left' do
    preparing = create(:lcm_submission, :preparing, opened_at: 61.minutes.ago)
    EvidenceTypeDraft.keep(preparing, path: form_path, attributes: {})

    get admin_declaration_submission_path(preparing)

    expect(response).to redirect_to(form_path)
    expect(flash.to_h).to eq('submission' => preparing.id)
  end

  it 'waits likewise when the gateway neither confirmed nor refused it' do
    submission.unconfirmed!('execution expired')

    get admin_declaration_submission_path(submission)

    expect(response).to have_http_status(:ok)
  end

  it 'goes back to the list, read again past the cache, with a success alert' do
    submission.settle!(LcmSubmission::SUCCEEDED)

    get admin_declaration_submission_path(submission)

    expect(response).to redirect_to(admin_declaration_requirements_path(relue: 1))
    expect(landed_status['class']).to include('fr-alert--success')
  end

  # What the Common Services answered is read again on arrival: in a flash, it
  # would travel in the session cookie, which holds 4 KB.
  it 'goes back to the form typed on a failure, carrying the submission alone' do
    fail_with({ 'code' => 'LCM:ERR:0003', 'message' => 'Soumission refusée', 'detail' => 'R-LCM-SUB-S073' })

    get admin_declaration_submission_path(submission)

    expect(response).to redirect_to(form_path)
    expect(flash.to_h).to eq('submission' => submission.id)
  end

  it 'redirects even when the answer carries fifty long exceptions' do
    fail_with(*Array.new(50) { |rank| { 'code' => 'LCM:ERR:0003', 'message' => "Refus #{rank} #{'x' * 300}", 'detail' => 'y' * 800 } })

    get admin_declaration_submission_path(submission)

    expect(response).to redirect_to(form_path)
  end

  it 'goes back to the form on an unreadable answer' do
    LcmResponse.create!(submission:, received_at: Time.current, action: 'Autre', content: '<inattendu/>')
    submission.settle!(LcmSubmission::UNREADABLE)

    get admin_declaration_submission_path(submission)

    expect(response).to redirect_to(form_path)
  end

  it 'goes back to the list with the failure when the draft is lost' do
    fail_with({ 'code' => 'LCM:ERR:0003', 'message' => 'Soumission refusée' })
    cache.clear

    get admin_declaration_submission_path(submission)

    expect(response).to redirect_to(admin_declaration_requirements_path(relue: 1))
    expect(landed_status.text).to include('LCM:ERR:0003 : Soumission refusée')
  end

  it 'goes back to the list with a warning once the deadline is past, with what the gateway said' do
    submission.update!(opened_at: 61.minutes.ago, sent_at: 61.minutes.ago, refusal: 'execution expired')

    get admin_declaration_submission_path(submission)

    expect(response).to redirect_to(admin_declaration_requirements_path(relue: 1))
    expect(landed_status['class']).to include('fr-alert--warning')
    expect(response.parsed_body.at_css('#etat-soumission').text).to include("Aucune réponse des Common Services une heure après l'enregistrement", 'execution expired')
  end

  it 'goes back to the list at once on an answer naming no submission' do
    LcmResponse.create!(received_at: Time.current, status: LcmResponseParser::FAILURE,
      exceptions: [{ 'code' => 'LCM:ERR:0003', 'message' => 'Refus' }])

    get admin_declaration_submission_path(submission)

    expect(response).to redirect_to(admin_declaration_requirements_path(relue: 1))
    expect(landed_status.text).to include('sans pouvoir être attribuée', 'LCM:ERR:0003 : Refus')
  end

  it 'refuses an agent nobody named administrator' do
    reset!
    sign_in(email: 'autre.agent@numerique.gouv.fr')

    get admin_declaration_submission_path(submission)

    expect(response).to redirect_to(admin_restricted_access_path)
  end
end
