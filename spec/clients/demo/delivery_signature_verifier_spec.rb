require 'rails_helper'

RSpec.describe Demo::DeliverySignatureVerifier do
  subject(:verifier) { described_class.new(key_set_url: PublicAddress.key_set) }

  let(:exchange) { Exchange.new(exchange_id: 'aaaaaaaa-0000-4000-8000-000000000001', conversation_id: 'conversation') }
  let(:signing_key) { JWT::JWK.new(Settings.delivery_signing_key_jwk).signing_key }
  let(:kid) { PublicKeySet.new(Settings.delivery_signing_key_jwk).kid }

  before { stub_oots_france_public_keys }

  def check(signature, body: 'octets', **expected)
    verifier.call(signature, body:,
      exchange_id: exchange.exchange_id, conversation_id: exchange.conversation_id, **expected)
  end

  it 'answers the payload of a delivery OOTS-France signed' do
    expect(check(DeliverySignature.new.call('octets', exchange)))
      .to include('exchange' => exchange.exchange_id, 'digest' => DeliverySignature.digest('octets'))
  end

  # Each claim that differs is named, so that the log tells a body altered on
  # the way from a delivery replayed under another exchange.
  it 'names the claims that differ from the delivery received' do
    expect { check(DeliverySignature.new.call('autres octets', exchange), conversation_id: 'autre') }
      .to raise_error(described_class::Refused, /digest, conversation/)
  end

  # This side's to fix, and not the sender's fault.
  it 'says a published key the gem cannot build is an unusable key set' do
    stub_request(:get, "#{Settings.oots_france_url}/auth/public_keys")
      .to_return(body: { keys: [{ use: 'sig', kty: 'EC', crv: 'P-256', x: 'pas-du-base64-!!', y: 'y' }] }.to_json)

    expect { check(DeliverySignature.new.call('octets', exchange)) }.to raise_error(UnusableKeySetError, /public_keys/)
  end

  # The signature is read against the keys published under `use: sig` alone.
  it 'refuses a signature naming the key published to encrypt for' do
    enc_kid = PublicKeySet.new(JWT::JWK.new(oots_france_key).export).kid

    expect { check(JWT.encode({ 'exchange' => 'x' }, signing_key, 'ES256', kid: enc_kid)) }
      .to raise_error(described_class::Refused)
  end

  # The algorithm is fixed by the verifier, never read from the token.
  it 'refuses a token announcing no signature algorithm at all' do
    unsigned = JWT.encode({ 'exchange' => exchange.exchange_id, 'conversation' => exchange.conversation_id,
                            'digest' => DeliverySignature.digest('octets') }, nil, 'none', kid:)

    expect { check(unsigned) }.to raise_error(described_class::Refused)
  end

  it 'refuses a signed payload that is no JSON object' do
    header = Base64.urlsafe_encode64({ alg: 'ES256', kid: }.to_json, padding: false)
    body = Base64.urlsafe_encode64('"une chaîne"', padding: false)
    signature = JWT::JWA.resolve('ES256').sign(data: "#{header}.#{body}", signing_key:)

    expect { check("#{header}.#{body}.#{Base64.urlsafe_encode64(signature, padding: false)}") }
      .to raise_error(described_class::Refused)
  end
end
