require 'rails_helper'

# OOTS-357: the evidence France holds for a French service provider without a
# delivery address, withdrawn once under its call token.
RSpec.describe 'GET /api/v1/demandes/:exchange_id/document' do
  include ActiveSupport::Testing::TimeHelpers

  let(:exchange) { create(:exchange, :sent) }
  let(:part) { MimePart.new(mime_type: 'application/pdf', content_id: 'cid:piece@oots', content: "%PDF-1.7\xFF\x00".b) }

  before do
    allow(Settings).to receive(:evidence_request_enabled?).and_return(true)
    register_reader
  end

  def withdraw(exchange, token: call_token)
    exchange_id = exchange.is_a?(Exchange) ? exchange.exchange_id : exchange
    get "/api/v1/demandes/#{exchange_id}/document", headers: token ? bearer(token) : {}
  end

  describe 'evidence held' do
    before { exchange.hold_evidence!(part) }

    # CA4, CA5, RG4, RG5.
    it 'hands the bytes over under their type, and erases them' do
      withdraw(exchange)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq('application/pdf')
      expect(response.body.b).to eq(part.content)
      expect(response.headers['Cache-Control']).to eq('no-store')
      expect(HeldEvidence.count).to eq(0)
    end

    # CA9, RG9: the same line as the evidence pushed.
    it 'journals the delivery with the fingerprint of what it handed over' do
      expect(AuditEvent.where(event_type: 'evidence_delivered')).not_to exist

      withdraw(exchange)

      expect(AuditEvent.sole).to have_attributes(
        event_type: 'evidence_delivered', exchange_id: exchange.exchange_id,
        evidence_digest: Digest::SHA256.hexdigest(part.content), evidence_mime_type: 'application/pdf',
        evidence_content_id: 'cid:piece@oots', evidence_requester_id: '00000000000002',
      )
    end

    # CA7, read through the contract the description holds it to.
    it 'says in the state before when to withdraw it' do
      get "/api/v1/demandes/#{exchange.exchange_id}", headers: bearer(call_token)

      expect(response.parsed_body).to include('statut' => 'delivered', 'documentARetirerAvant' => be_present)
    end

    # CA7.
    it 'leaves the state without documentARetirerAvant once withdrawn' do
      withdraw(exchange)
      get "/api/v1/demandes/#{exchange.exchange_id}", headers: bearer(call_token)

      expect(response.parsed_body).to include('statut' => 'delivered')
      expect(response.parsed_body).not_to have_key('documentARetirerAvant')
    end

    # CA8.
    it 'answers 410 to a second withdrawal' do
      withdraw(exchange)
      withdraw(exchange)

      expect(response).to have_http_status(:gone)
      expect(response.parsed_body).to include('code' => 'document_efface', 'erreur' => be_present)
    end

    # CA6, RG6: past the term, whether or not the sweep has run.
    it 'answers 410 past the term, the sweep not having run' do
      travel_to(24.hours.from_now + 1.second) { withdraw(exchange, token: call_token) }

      expect(response).to have_http_status(:gone)
      expect(response.parsed_body['code']).to eq('document_efface')
      expect(AuditEvent.count).to eq(0)
    end

    # CA4.
    it 'answers 404 to another registered requester, and keeps the evidence' do
      RequesterRegistration.register!(siret: '00000000000003', name: 'Autre mairie', jwks_url: 'https://autre.example/cles',
        procedures: { '00' => nil })

      withdraw(exchange, token: call_token(iss: '00000000000003'))

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body['code']).to eq('demande_inconnue')
      expect(HeldEvidence.count).to eq(1)
    end

    # CA12, RG12: the token a card presents names its exchange, and withdraws
    # nothing, not even that one.
    it 'answers 404 to a token narrowed to the exchange, and keeps the evidence' do
      withdraw(exchange, token: call_token(echange: exchange.exchange_id))

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body['code']).to eq('demande_inconnue')
      expect(HeldEvidence.count).to eq(1)

      withdraw(exchange)
      expect(response).to have_http_status(:ok)
    end

    it 'answers 401 without a token, and keeps the evidence' do
      withdraw(exchange, token: nil)

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body['code']).to eq('jeton_invalide')
      expect(HeldEvidence.count).to eq(1)
    end

    it 'answers 401 to the beneficiary token' do
      withdraw(exchange, token: requester_token)

      expect(response).to have_http_status(:unauthorized)
    end

    it 'journals none of its refusals' do
      withdraw(exchange, token: nil)
      withdraw(exchange, token: call_token(echange: exchange.exchange_id))

      expect(AuditEvent.count).to eq(0)
    end
  end

  # CA8, RG8.
  describe 'no evidence held' do
    %i[pending sent preview_required deferred].each do |status|
      it "answers 404 document_pas_arrive while the exchange is #{status}" do
        exchange.update_columns(status: status.to_s)

        withdraw(exchange)

        expect(response).to have_http_status(:not_found)
        expect(response.parsed_body['code']).to eq('document_pas_arrive')
      end
    end

    %w[delivered failed declined unmatched].each do |status|
      it "answers 404 document_non_garde for an exchange #{status} without holding" do
        exchange.update_columns(status:)

        withdraw(exchange)

        expect(response).to have_http_status(:not_found)
        expect(response.parsed_body['code']).to eq('document_non_garde')
      end
    end

    it 'answers 404 demande_inconnue for an exchange it never opened' do
      withdraw('un-echange-inconnu')

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body['code']).to eq('demande_inconnue')
    end

    it 'answers 404 demande_inconnue for an exchange France answers' do
      withdraw(create(:exchange, :received))

      expect(response.parsed_body['code']).to eq('demande_inconnue')
    end
  end

  it 'answers 501 when the querying is not enabled' do
    allow(Settings).to receive(:evidence_request_enabled?).and_return(false)

    withdraw(exchange, token: nil)

    expect(response).to have_http_status(:not_implemented)
    expect(response.parsed_body['code']).to eq('service_ferme')
  end
end
