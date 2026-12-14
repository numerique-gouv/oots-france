require 'rails_helper'

RSpec.describe 'Demo::EvidenceDeliveries' do
  let(:content) { "%PDF-1.4\ndrapeau".b }
  let(:query) do
    { echange: DemoContractStubs::ACCEPTED_EXCHANGE, conversation: DemoContractStubs::ACCEPTED_CONVERSATION }
  end

  before { stub_oots_france_public_keys }

  # Signed as `EvidenceForwarder` signs it: for the exchange the address names,
  # over the body sent.
  def signature_for(body, echange: query[:echange], conversation: query[:conversation])
    DeliverySignature.new.call(body, Exchange.new(exchange_id: echange, conversation_id: conversation))
  end

  def post_delivery(body, type: EvidenceType::PDF, signature: signature_for(body), **overrides)
    headers = { 'CONTENT_TYPE' => type, 'Oots-Signature' => signature }.compact

    post '/demo/oots/document', params: body, headers:, env: { 'QUERY_STRING' => query.merge(overrides).to_query }
  end

  def deliver(**) = post_delivery(content, signature: signature_for(content, **), **)

  # The address is a service provider's, not the console's: `EvidenceForwarder`
  # calls it from a worker, with no session and no operator behind it.
  it 'takes a delivery without any operator being signed in' do
    deliver

    expect(response).to have_http_status(:ok)
  end

  # OOTS-395 RG17: the user opens the evidence from the request card, for as
  # long as OOTS-France holds it; the procedure keeps nothing of it.
  it 'keeps nothing of what it is delivered, whatever exchange it names' do
    registered_request

    deliver(echange: 'cccccccc-0000-4000-8000-000000000009')
    deliver

    expect(response).to have_http_status(:ok)
    expect(Demo::Request.sole.attributes.keys).to contain_exactly(
      'id', 'exchange_id', 'journey_id', 'requirement_uuid', 'created_at', 'updated_at',
    )
  end

  # CA9 of OOTS-346: the procedure takes its delivery as any service provider
  # must, refusing what OOTS-France did not sign.
  describe 'the signature it checks' do
    it 'refuses a delivery carrying no signature' do
      post_delivery(content, signature: nil)

      expect(response).to have_http_status(:unauthorized)
    end

    it 'refuses a delivery whose body changed since it was signed' do
      post_delivery("#{content}altéré".b, signature: signature_for(content))

      expect(response).to have_http_status(:unauthorized)
    end

    it 'refuses a delivery signed by a key OOTS-France does not publish' do
      other = OpenSSL::PKey::EC.generate('prime256v1')
      kid = PublicKeySet.new(Settings.delivery_signing_key_jwk).kid
      forged = JWT.encode({ 'echange' => query[:echange], 'conversation' => query[:conversation],
                            'empreinte' => DeliverySignature.digest(content), 'iat' => Time.current.to_i },
        other, 'ES256', kid:)

      post_delivery(content, signature: forged)

      expect(response).to have_http_status(:unauthorized)
    end

    # Signed for one exchange, it is no proof for another.
    it 'refuses a delivery signed for another exchange' do
      post_delivery(content, signature: signature_for(content, echange: 'cccccccc-0000-4000-8000-000000000009'))

      expect(response).to have_http_status(:unauthorized)
    end

    it 'refuses a delivery signed for another conversation' do
      post_delivery(content, signature: signature_for(content, conversation: 'cccccccc-0000-4000-8000-00000000000a'))

      expect(response).to have_http_status(:unauthorized)
    end

    it 'refuses something that is no signature at all' do
      post_delivery(content, signature: 'pas-une-signature')

      expect(response).to have_http_status(:unauthorized)
    end

    # A key set published before the signing key was added, still in cache: read
    # once more past the cache rather than blaming the sender.
    it 'reads the key set again past its cache when it publishes no signing key' do
      stale = { keys: [JWT::JWK.new(oots_france_key).export.merge(use: 'enc')] }.to_json
      stub_request(:get, "#{Settings.oots_france_url}/auth/cles_publiques")
        .to_return({ body: stale }, { body: PublicKeySet.document(
          PublicKeySet.new(Settings.delivery_signing_key_jwk, use: PublicKeySet::SIGNATURE),
        ).to_json })

      deliver

      expect(response).to have_http_status(:ok)
    end

    it 'answers 503 to a key set that publishes no signing key at all' do
      stub_request(:get, "#{Settings.oots_france_url}/auth/cles_publiques")
        .to_return(body: { keys: [JWT::JWK.new(oots_france_key).export.merge(use: 'enc')] }.to_json)

      deliver

      expect(response).to have_http_status(:service_unavailable)
    end

    # The fault of this side and not the sender's, said as such.
    it 'answers 503 while the key set of OOTS-France cannot be read' do
      stub_request(:get, "#{Settings.oots_france_url}/auth/cles_publiques").to_timeout

      deliver

      expect(response).to have_http_status(:service_unavailable)
    end
  end
end
