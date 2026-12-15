require 'rails_helper'

RSpec.describe CallToken do
  subject(:opener) { described_class.new(requesters:, key_fetcher: requester_key_fetcher) }

  let(:requester) { build(:evidence_requester) }
  let(:requesters) { instance_double(Directories::EvidenceRequesters, find: requester) }

  it 'names the requester the token is signed by, narrowed to no exchange' do
    opened = opener.open(call_token)

    expect(opened.requester).to eq(requester)
    expect(opened.exchange_id).to be_nil
    expect(requesters).to have_received(:find).with('00000000000002')
  end

  # RG10 of OOTS-349: the optional claim that narrows the token to one exchange.
  it 'hands back the exchange the token narrows itself to' do
    expect(opener.open(call_token(exchange: 'aaaaaaaa-0000-4000-8000-000000000001')).exchange_id)
      .to eq('aaaaaaaa-0000-4000-8000-000000000001')
  end

  describe 'the exchanges it admits' do
    it 'admits every exchange of its requester when narrowed to none' do
      expect(opener.open(call_token)).to be_admits('n-importe-lequel')
    end

    it 'admits only the exchange it is narrowed to' do
      opened = opener.open(call_token(exchange: 'le-premier'))

      expect(opened).to be_admits('le-premier')
      expect(opened).not_to be_admits('le-second')
    end
  end

  # A `kid` absent from the set held makes the verifier ask again, forcing a
  # reading: what lets a requester rotate its keys.
  it 'reads the key set again for a key it does not hold yet' do
    stale = JWT::JWK::Set.new([JWT::JWK.new(OpenSSL::PKey::EC.generate('prime256v1')).export])
    fresh = JWT::JWK::Set.new([JWT::JWK.new(requester_signing_key).export])
    allow(requester_key_fetcher).to receive(:call) { |_url, force:, **| force ? fresh : stale }

    expect(opener.open(call_token).requester).to eq(requester)
    expect(requester_key_fetcher).to have_received(:call).with(requester.jwks_url, force: true, public_hosts_only: false)
  end

  # OOTS-401: a registration's requester has its keys read on a public host alone.
  it 'has the keys read on a public host alone where the requester asks it' do
    requester.public_hosts_only = true

    opener.open(call_token)

    expect(requester_key_fetcher).to have_received(:call).with(requester.jwks_url, force: anything, public_hosts_only: true)
  end

  # RG6 of OOTS-349: a reading spends nothing.
  it 'opens the same token twice' do
    token = call_token

    expect { 2.times { opener.open(token) } }.not_to raise_error
  end

  {
    'unreadable' => -> { 'pas-un-jeton' },
    'signed with a key the requester does not publish' => -> { call_token(signing_key: OpenSSL::PKey::EC.generate('prime256v1')) },
    'addressed to another deployment' => -> { call_token(aud: 'https://autre.example') },
    'without aud' => -> { call_token(aud: nil) },
    'without exp' => -> { call_token(exp: nil) },
    'expired' => -> { call_token(exp: 1.minute.ago.to_i) },
    'expiring in ten minutes' => -> { call_token(exp: 10.minutes.from_now.to_i) },
    'narrowed to an exchange that is no string' => -> { call_token(exchange: 42) },
    'narrowed to an empty exchange' => -> { call_token(exchange: '') },
    'without iss' => -> { call_token(iss: nil) },
    'signed with another algorithm' => lambda {
      JWT.encode({ 'iss' => '00000000000002', 'aud' => Settings.oots_france_url, 'exp' => 4.minutes.from_now.to_i },
        'un-secret', 'HS256')
    },
    # CA6 of OOTS-349: the beneficiary token, five segments, does not open as a call token.
    'that is a beneficiary token' => -> { requester_token },
  }.each do |what, token|
    it "refuses a token #{what}" do
      expect { opener.open(instance_exec(&token)) }.to raise_error(InvalidTokenError)
    end
  end

  it 'lets a SIRET nobody registered through as such' do
    allow(requesters).to receive(:find).and_raise(EvidenceRequesterNotFound, 'inconnu')

    expect { opener.open(call_token(iss: '00000000000009')) }.to raise_error(EvidenceRequesterNotFound)
  end

  # Upstream of the token: the requester's server, which the caller is told
  # apart from a bad token.
  it 'tells an unreachable key set apart from a bad token, by its host alone' do
    allow(requester_key_fetcher).to receive(:call).and_raise(Faraday::ConnectionFailed, 'connexion refusée')

    expect { opener.open(call_token) }.to raise_error(UnusableKeySetError,
      "l'adresse des clés que l'inscription déclare, sur localhost, n'a pas répondu : connexion refusée")
  end

  # OOTS-404, RG11: a key set that is not JSON is the requester's server too.
  it 'tells a key set that is not JSON apart from a bad token' do
    allow(requester_key_fetcher).to receive(:call).and_raise(JSON::ParserError, "unexpected token at '<html>'")

    expect { opener.open(call_token) }.to raise_error(UnusableKeySetError)
  end

  # RG12.
  it 'refuses a token whose payload is not JSON as invalid' do
    header = Base64.urlsafe_encode64({ alg: 'ES256' }.to_json, padding: false)

    expect { opener.open("#{header}.#{Base64.urlsafe_encode64('pas du json', padding: false)}.x") }
      .to raise_error(InvalidTokenError)
  end
end
