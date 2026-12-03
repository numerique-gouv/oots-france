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
    registered_request

    deliver

    expect(response).to have_http_status(:created)
  end

  # CA1, first half: the bytes are filed as they arrived.
  it 'files the evidence on the request that asked for it' do
    registered_request

    deliver

    expect(Demo::Request.sole.evidence).to eq(content)
  end

  # Kept with the type it was handed under, which is the format the exchange
  # requested, to serve it as what it is.
  it 'files the type the evidence was delivered under' do
    registered_request

    post_delivery('<statut/>', type: 'application/xml')

    expect(Demo::Request.sole).to have_attributes(evidence: '<statut/>', evidence_mime_type: 'application/xml')
  end

  # CA5. Chapter 4.10 §4.1, informative, has an unplaceable delivery logged for
  # investigation and asks for nothing more; refusing it as well is this
  # procedure's decision, so that the exchange is accounted for on the side that
  # opened it — `EvidenceForwarder` raises on the status.
  it 'refuses a delivery naming an exchange it never opened' do
    deliver(echange: 'cccccccc-0000-4000-8000-000000000009')

    expect(response).to have_http_status(:not_found)
    expect(Demo::Request.count).to be_zero
  end

  # Served back under its type, which `send_data` cannot do without: a delivery
  # naming none, or one outside `OOTSMediaTypes`, is refused rather than filed.
  [nil, 'text/html'].each do |type|
    it "refuses a delivery under #{type.inspect}" do
      registered_request

      post_delivery('<p/>', type:)

      expect(response).to have_http_status(:unsupported_media_type)
      expect(Demo::Request.sole.evidence).to be_nil
    end
  end

  it 'refuses a delivery carrying no bytes' do
    registered_request

    post_delivery('')

    expect(response).to have_http_status(:unprocessable_content)
  end

  # CA9 of OOTS-346: the procedure takes its delivery as any service provider
  # must, refusing what OOTS-France did not sign — and files nothing of it.
  describe 'the signature it checks' do
    before { registered_request }

    it 'refuses a delivery carrying no signature' do
      post_delivery(content, signature: nil)

      expect(response).to have_http_status(:unauthorized)
      expect(Demo::Request.sole.evidence).to be_nil
    end

    it 'refuses a delivery whose body changed since it was signed' do
      post_delivery("#{content}altéré".b, signature: signature_for(content))

      expect(response).to have_http_status(:unauthorized)
      expect(Demo::Request.sole.evidence).to be_nil
    end

    it 'refuses a delivery signed by a key OOTS-France does not publish' do
      other = OpenSSL::PKey::EC.generate('prime256v1')
      kid = PublicKeySet.new(Settings.delivery_signing_key_jwk).kid
      forged = JWT.encode({ 'echange' => query[:echange], 'conversation' => query[:conversation],
                            'empreinte' => DeliverySignature.digest(content), 'iat' => Time.current.to_i },
        other, 'ES256', kid:)

      post_delivery(content, signature: forged)

      expect(response).to have_http_status(:unauthorized)
      expect(Demo::Request.sole.evidence).to be_nil
    end

    # Signed for one exchange, it is no proof for another.
    it 'refuses a delivery signed for another exchange' do
      post_delivery(content, signature: signature_for(content, echange: 'cccccccc-0000-4000-8000-000000000009'))

      expect(response).to have_http_status(:unauthorized)
      expect(Demo::Request.sole.evidence).to be_nil
    end

    it 'refuses a delivery signed for another conversation' do
      post_delivery(content, signature: signature_for(content, conversation: 'cccccccc-0000-4000-8000-00000000000a'))

      expect(response).to have_http_status(:unauthorized)
      expect(Demo::Request.sole.evidence).to be_nil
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

      expect(response).to have_http_status(:created)
    end

    it 'answers 503 to a key set that publishes no signing key at all' do
      stub_request(:get, "#{Settings.oots_france_url}/auth/cles_publiques")
        .to_return(body: { keys: [JWT::JWK.new(oots_france_key).export.merge(use: 'enc')] }.to_json)

      deliver

      expect(response).to have_http_status(:service_unavailable)
      expect(Demo::Request.sole.evidence).to be_nil
    end

    # The fault of this side and not the sender's, said as such.
    it 'answers 503 while the key set of OOTS-France cannot be read' do
      stub_request(:get, "#{Settings.oots_france_url}/auth/cles_publiques").to_timeout

      deliver

      expect(response).to have_http_status(:service_unavailable)
      expect(Demo::Request.sole.evidence).to be_nil
    end
  end
end
