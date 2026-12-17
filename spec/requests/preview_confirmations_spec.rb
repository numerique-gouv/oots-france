require 'rails_helper'

RSpec.describe 'POST /api/v1/evidence_requests/:exchange/preview' do
  let(:exchange) { create(:exchange, :preview_required, :with_request_basis) }
  let(:parameters) { { returnUrl: 'https://demarche.example.fr/reprise' } }
  let(:requester) { build(:evidence_requester, id: exchange.evidence_requester_id) }
  let(:beneficiary) { build(:natural_person) }
  let(:confirmed) do
    # The exchange as the chain leaves it, the second request gone.
    reopened = build(:exchange, :preview_confirmed, exchange_id: exchange.exchange_id,
      conversation_id: exchange.conversation_id)

    Interactor::Context.build(exchange: reopened, preview_link: PreviewLink.new(
      location: exchange.preview_location, return_location: 'https://oots.example.fr/retour/x',
      specification: exchange.specification,
    ))
  end

  before do
    allow(Settings).to receive(:evidence_request_enabled?).and_return(true)
    allow(EvidenceRequest::Authenticate).to receive(:call)
      .and_return(Interactor::Context.build(requester:, beneficiary:))
    allow(EvidenceRequest::ConfirmPreview).to receive(:call).and_return(confirmed)
  end

  def confirm(params = parameters, awaiting: exchange, token: 'un-jeton')
    post("/api/v1/evidence_requests/#{awaiting.exchange_id}/preview", params:, as: :json,
      headers: token ? bearer(token) : {})
  end

  # CA2 of OOTS-67.
  it 'accepts, and answers with the link to present' do
    confirm

    expect(response).to have_http_status(:accepted)
    expect(response.parsed_body).to include(
      'exchange' => exchange.exchange_id, 'status' => 'sent',
      'previewLocation' => exchange.preview_location, 'previewMethod' => 'GET',
    )
    expect(response.parsed_body).not_to have_key('previewBody')
  end

  it 'hands the chain what the token names and the address it was given' do
    confirm

    expect(EvidenceRequest::Authenticate).to have_received(:call).with(hash_including(token: 'un-jeton'))
    expect(EvidenceRequest::ConfirmPreview).to have_received(:call).with(hash_including(
      exchange:, requester:, beneficiary:, resume_location: 'https://demarche.example.fr/reprise',
    ))
  end

  # CA12 of OOTS-269: the first request carried the user's answer, which the
  # exchange kept without its value.
  describe 'an exchange whose first request answered a question of the Data Service Directory' do
    let(:question) { build(:evidence_provider_classification) }
    let(:exchange) do
      create(:exchange, :preview_required, :with_request_basis).tap do |opened|
        basis = opened.request_basis.to_h.merge('provider_classifications' => [question.answered('TC03').to_h])
        opened.update!(request_basis: RequestBasis.from_h(basis))
      end
    end

    it 'keeps the question and not the answer' do
      expect(exchange.reload.request_basis.provider_classifications.map(&:supported_value)).to eq([nil])
    end

    it 'hands the chain the answer given again' do
      confirm(parameters.merge(providerClassification: { question.id => 'TC03' }))

      expect(response).to have_http_status(:accepted)
      expect(EvidenceRequest::ConfirmPreview).to have_received(:call)
        .with(hash_including(provider_classification_answers: { question.id => 'TC03' }))
    end

    it 'refuses an answer that is no text, before emitting anything' do
      confirm(parameters.merge(providerClassification: { question.id => { 'valeur' => 'TC03' } }))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('provider_classification_invalid')
      expect(EvidenceRequest::ConfirmPreview).not_to have_received(:call)
    end

    it 'refuses a confirmation that does not give it again, before emitting anything' do
      confirm

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('provider_classifications_incomplete')
      expect(EvidenceRequest::ConfirmPreview).not_to have_received(:call)
    end
  end

  # CA3 of OOTS-67.
  describe 'what it refuses before emitting anything' do
    it 'refuses a confirmation without its token' do
      confirm(token: nil)

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body).to include('code' => 'invalid_token', 'error' => be_present)
      expect(EvidenceRequest::ConfirmPreview).not_to have_received(:call)
    end

    # CA17: the same reason, the same code, on every route.
    it 'refuses a token the authentication refused, under the code of the request' do
      allow(EvidenceRequest::Authenticate).to receive(:call).and_return(failure(:invalid_token, 'déjà présenté'))

      confirm

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body).to eq('code' => 'invalid_token', 'error' => 'déjà présenté')
    end

    # RG9 of OOTS-345: another requester's exchange is as unknown as one that
    # never existed.
    it 'answers 404 under the token of a requester that did not open the exchange' do
      allow(EvidenceRequest::Authenticate).to receive(:call)
        .and_return(Interactor::Context.build(requester: build(:evidence_requester, id: '00000000000009'), beneficiary:))

      confirm

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body['code']).to eq('unknown_exchange')
      expect(EvidenceRequest::ConfirmPreview).not_to have_received(:call)
    end

    it 'refuses an address to bring the user back to that is not one' do
      confirm(parameters.merge(returnUrl: 'retour'))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('return_url_invalid')
      expect(EvidenceRequest::ConfirmPreview).not_to have_received(:call)
    end

    it 'refuses an exchange that awaits no confirmation' do
      confirm(awaiting: create(:exchange, :delivered))

      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body['code']).to eq('preview_not_awaited')
      expect(EvidenceRequest::ConfirmPreview).not_to have_received(:call)
    end

    # CA15: the chain decides a race under its lock, and says so the same way.
    it 'reports a confirmation another one overtook as a conflict too' do
      allow(EvidenceRequest::ConfirmPreview).to receive(:call).and_return(failure(:preview_not_awaited, 'déjà'))

      confirm

      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body['code']).to eq('preview_not_awaited')
    end

    it 'answers 404 for an exchange France did not ask for' do
      confirm(awaiting: create(:exchange, :received, :preview_required))

      expect(response).to have_http_status(:not_found)
    end

    it 'journals the refusal, which no gateway log would hold' do
      confirm(parameters.merge(returnUrl: 'retour'))

      expect(AuditEvent.last).to have_attributes(event_type: 'request_refused', exchange_id: exchange.exchange_id)
    end
  end

  it 'answers 501 under its own code when the querying is not enabled' do
    allow(Settings).to receive(:evidence_request_enabled?).and_return(false)

    confirm

    expect(response).to have_http_status(:not_implemented)
    expect(response.parsed_body['code']).to eq('service_closed')
  end

  # CA13 of OOTS-67: on 1.2, a POST sends the return address in its body.
  it 'hands over the body a POST sends, on 1.2' do
    legacy = create(:exchange, :preview_required, :legacy_line, preview_method: 'POST')
    link = PreviewLink.new(location: legacy.preview_location, return_location: 'https://oots.example.fr/retour/x',
      specification: legacy.specification, preview_method: 'POST')
    allow(EvidenceRequest::ConfirmPreview).to receive(:call)
      .and_return(Interactor::Context.build(exchange: legacy, preview_link: link))

    confirm(awaiting: legacy)

    expect(response.parsed_body).to include('previewMethod' => 'POST',
      'previewBody' => 'returnurl=https%3A%2F%2Foots.example.fr%2Fretour%2Fx&returnmethod=GET')
  end

  def failure(key, message)
    Interactor::Context.build.tap do |context|
      context.fail!(error: { key:, errors: [message] })
    rescue Interactor::Failure
      nil
    end
  end
end
