require 'rails_helper'

# OOTS-357: the evidence France holds for a French service provider; OOTS-394:
# held twenty-four hours, handed over at every withdrawal, and opened by the
# user's request card under the call token narrowed to its exchange.
RSpec.describe 'GET /api/v1/evidence_requests/:exchange_id/document' do
  include ActiveSupport::Testing::TimeHelpers

  let(:exchange) { create(:exchange, :sent) }
  let(:part) { MimePart.new(mime_type: 'application/pdf', content_id: 'cid:piece@oots', content: "%PDF-1.7\xFF\x00".b) }

  before do
    allow(Settings).to receive(:evidence_request_enabled?).and_return(true)
    register_reader
  end

  def withdraw(exchange, token: call_token)
    exchange_id = exchange.is_a?(Exchange) ? exchange.exchange_id : exchange
    get "/api/v1/evidence_requests/#{exchange_id}/document", headers: token ? bearer(token) : {}
  end

  describe 'evidence held' do
    before { exchange.hold_evidence!(part) }

    # CA4, CA5, RG4, RG5 of OOTS-357; RG8 of OOTS-394.
    it 'hands the bytes over under their type, and keeps them' do
      withdraw(exchange)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq('application/pdf')
      expect(response.body.b).to eq(part.content)
      expect(response.headers['Cache-Control']).to eq('no-store')
      expect(HeldEvidence.count).to eq(1)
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
      get "/api/v1/evidence_requests/#{exchange.exchange_id}", headers: bearer(call_token)

      expect(response.parsed_body).to include('status' => 'delivered', 'heldUntil' => be_present)
    end

    # CA10 of OOTS-394.
    it 'keeps heldUntil in the state once withdrawn' do
      withdraw(exchange)
      get "/api/v1/evidence_requests/#{exchange.exchange_id}", headers: bearer(call_token)

      expect(response.parsed_body).to include('status' => 'delivered', 'heldUntil' => be_present)
    end

    # CA8 of OOTS-394.
    it 'hands the same bytes over at a second withdrawal' do
      withdraw(exchange)
      withdraw(exchange)

      expect(response).to have_http_status(:ok)
      expect(response.body.b).to eq(part.content)
      expect(AuditEvent.where(event_type: 'evidence_delivered').count).to eq(1)
    end

    # CA9 of OOTS-394: past the term, whether or not the sweep has run, under
    # either token.
    [{}, :narrowed].each do |narrowing|
      it "answers 410 past the term, the sweep not having run#{' (narrowed token)' if narrowing == :narrowed}" do
        travel_to(24.hours.from_now + 1.second) do
          withdraw(exchange, token: narrowing == :narrowed ? call_token(exchange: exchange.exchange_id) : call_token)
        end

        expect(response).to have_http_status(:gone)
        expect(response.parsed_body).to include('code' => 'evidence_erased', 'error' => be_present)
        expect(AuditEvent.count).to eq(0)
      end
    end

    # CA4.
    it 'answers 404 to another registered requester, and keeps the evidence' do
      RequesterRegistration.register!(siret: '00000000000003', name: 'Autre mairie', jwks_url: 'https://autre.example/cles',
        procedures: { '00' => nil })

      withdraw(exchange, token: call_token(iss: '00000000000003'))

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body['code']).to eq('unknown_exchange')
      expect(HeldEvidence.count).to eq(1)
    end

    # CA5, CA6 and CA11 of OOTS-394: the token a card presents opens its
    # exchange's document, the bytes that arrived, and journals nothing.
    it 'hands the evidence over to a token narrowed to the exchange, and journals nothing' do
      withdraw(exchange, token: call_token(exchange: exchange.exchange_id))

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq('application/pdf')
      expect(Digest::SHA256.hexdigest(response.body.b)).to eq(Digest::SHA256.hexdigest(part.content))
      expect(AuditEvent.count).to eq(0)
    end

    # CA5 of OOTS-394.
    it 'answers 404 to a token narrowed to another exchange' do
      other = create(:exchange, :sent).tap { it.hold_evidence!(part) }

      withdraw(other, token: call_token(exchange: exchange.exchange_id))

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body['code']).to eq('unknown_exchange')
    end

    it 'answers 401 without a token, and keeps the evidence' do
      withdraw(exchange, token: nil)

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body['code']).to eq('invalid_token')
      expect(HeldEvidence.count).to eq(1)
    end

    it 'answers 401 to the beneficiary token' do
      withdraw(exchange, token: requester_token)

      expect(response).to have_http_status(:unauthorized)
    end

    it 'journals none of its refusals' do
      withdraw(exchange, token: nil)
      withdraw(exchange, token: call_token(exchange: 'un-autre-echange'))

      expect(AuditEvent.count).to eq(0)
    end
  end

  # CA8, RG8.
  describe 'no evidence held' do
    %i[pending sent preview_required deferred].each do |status|
      it "answers 404 evidence_not_arrived while the exchange is #{status}" do
        exchange.update_columns(status: status.to_s)

        withdraw(exchange)

        expect(response).to have_http_status(:not_found)
        expect(response.parsed_body['code']).to eq('evidence_not_arrived')
      end
    end

    %w[delivered failed declined unmatched].each do |status|
      it "answers 404 evidence_not_held for an exchange #{status} without holding" do
        exchange.update_columns(status:)

        withdraw(exchange)

        expect(response).to have_http_status(:not_found)
        expect(response.parsed_body['code']).to eq('evidence_not_held')
      end
    end

    it 'answers 404 unknown_exchange for an exchange it never opened' do
      withdraw('un-echange-inconnu')

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body['code']).to eq('unknown_exchange')
    end

    it 'answers 404 unknown_exchange for an exchange France answers' do
      withdraw(create(:exchange, :received))

      expect(response.parsed_body['code']).to eq('unknown_exchange')
    end
  end

  it 'answers 501 when the querying is not enabled' do
    allow(Settings).to receive(:evidence_request_enabled?).and_return(false)

    withdraw(exchange, token: nil)

    expect(response).to have_http_status(:not_implemented)
    expect(response.parsed_body['code']).to eq('service_closed')
  end

  # CA5 of OOTS-500: the test requester withdraws what France holds for it.
  describe 'evidence held for the test requester' do
    let(:exchange) { create(:exchange, :sent, evidence_requester_id: TestRequester::ID) }

    before { exchange.hold_evidence!(part) }

    it 'hands the bytes over under its call token' do
      withdraw(exchange, token: call_token(**test_requester_signing))

      expect(response).to have_http_status(:ok)
      expect(response.body.b).to eq(part.content)
    end
  end
end
