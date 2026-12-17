require 'rails_helper'

RSpec.describe BeneficiaryToken do
  subject(:opener) { described_class.new(requesters:, key_fetcher: fetcher) }

  let(:requester) { build(:evidence_requester) }
  let(:requesters) { instance_double(Directories::EvidenceRequesters, find: requester) }

  # Ours: opens the envelope.
  let(:decryption_key) { OpenSSL::PKey::RSA.generate(2048) }
  # The requester's: authenticates what is inside.
  let(:signing_key) { OpenSSL::PKey::EC.generate('prime256v1') }

  let(:fetcher) { instance_double(JwksFetcher, call: JWT::JWK::Set.new([JWT::JWK.new(signing_key).export])) }

  let(:claims) do
    { 'levelOfAssurance' => 'Substantial', 'familyName' => 'Dupont', 'givenName' => 'Sophie',
      'dateOfBirth' => '1965-11-25', 'iss' => requester.id, 'aud' => Settings.oots_france_url,
      'exp' => 4.minutes.from_now.to_i, 'jti' => 'f0c1e9a4-3c55-4d4c-9b1d-4a5c3c1d2e7f' }
  end

  before do
    allow(Settings).to receive(:private_key_jwk)
      .and_return(JWT::JWK.new(decryption_key).export(include_private: true).transform_keys(&:to_s))
  end

  it 'names the beneficiary the token carries' do
    expect(opener.open(token).beneficiary)
      .to have_attributes(family_name: 'Dupont', given_name: 'Sophie', date_of_birth: '1965-11-25')
  end

  # The level the portal obtained at the eIDAS authentication, carried word for
  # word: chapter 4.5.1 §3.6 makes the requester answerable for it matching what
  # actually took place, so nothing here supplies one.
  describe 'the level of assurance' do
    it 'carries the level the token declares' do
      expect(opener.open(token).beneficiary.level_of_assurance).to eq('Substantial')
    end

    it 'refuses a token that declares none' do
      expect { opener.open(encrypt(sign(claims.except('levelOfAssurance')))) }
        .to raise_error(InvalidTokenError, /Le niveau de garantie/)
    end

    it 'refuses a level the code list does not publish, naming it and the three admitted' do
      expect { opener.open(encrypt(sign(claims.merge('levelOfAssurance' => 'Medium')))) }
        .to raise_error(InvalidTokenError, /Medium.*Low, Substantial, High/)
    end
  end

  # Chapter 2.1 §2.4 leaves both optional, and FranceConnect+ publishes the sex
  # of a European user in the lower case of the eIDAS SAML attribute, where
  # `Gender-CodeList` codes it capitalised.
  describe 'the optional attributes' do
    it 'leaves both unset when the token carries neither' do
      expect(opener.open(token).beneficiary).to have_attributes(gender: nil, place_of_birth: nil)
    end

    it 'carries the place of birth as it was written' do
      opened = opener.open(encrypt(sign(claims.merge('placeOfBirth' => 'Aarhus')))).beneficiary

      expect(opened.place_of_birth).to eq('Aarhus')
    end

    it 'writes the sex in the vocabulary of the code list' do
      written = %w[male female unspecified].map do |announced|
        opener.open(encrypt(sign(claims.merge('gender' => announced)))).beneficiary.gender
      end

      expect(written).to eq(%w[Male Female Unspecified])
    end

    # Refused rather than capitalised into a value the code list still would not
    # publish, and refused naming what the portal sent: `Other` in the message
    # would send whoever reads it looking for a value nobody wrote.
    it 'refuses a sex the code list does not publish, naming what was sent' do
      expect { opener.open(encrypt(sign(claims.merge('gender' => 'other')))) }
        .to raise_error(InvalidTokenError, /other.*male, female, unspecified/)
    end

    # Refused here though `NaturalPerson` would admit it: the model answers for
    # what a correspondent may send us, this token for what France writes, and
    # chapter 2.1 puts what France writes in the eIDAS profile.
    it 'refuses a sex written in the numeric profile the portal never sends' do
      expect { opener.open(encrypt(sign(claims.merge('gender' => '2')))) }
        .to raise_error(InvalidTokenError, /2.*male, female, unspecified/)
    end

    it 'refuses a sex the token carries empty' do
      expect { opener.open(encrypt(sign(claims.merge('gender' => '')))) }
        .to raise_error(InvalidTokenError)
    end
  end

  # `R-EDM-REQ-C040`: the requester writes what it received, and a token whose
  # identifier could never travel is turned away here rather than in a message
  # the correspondent refuses.
  describe 'the eIDAS identifier' do
    it 'carries an identifier of the shape the rule imposes' do
      opened = opener.open(encrypt(sign(claims.merge('eidasIdentifier' => 'ES/AT/02635542Y')))).beneficiary

      expect(opened.eidas_identifier).to eq('ES/AT/02635542Y')
    end

    it 'refuses an identifier the rule would not admit' do
      expect { opener.open(encrypt(sign(claims.merge('eidasIdentifier' => '02635542Y')))) }
        .to raise_error(InvalidTokenError, %r{PAYS/PAYS/IDENTIFIANT})
    end
  end

  # Both lists are fixed by the code. A token allowed to name the algorithms
  # used to open and to check it is an algorithm-confusion surface where the
  # attacker picks the ground.
  describe 'the algorithms it accepts' do
    it 'refuses a token encrypted under another key-management algorithm' do
      other = encrypt(sign(claims), alg: 'RSA-OAEP')

      expect { opener.open(other) }
        .to raise_error(InvalidTokenError, %r{RSA-OAEP/A256GCM.*attendu RSA-OAEP-256/A256GCM})
    end

    it 'refuses a token encrypted under another content-encryption algorithm' do
      other = encrypt(sign(claims), enc: 'A128GCM')

      expect { opener.open(other) }.to raise_error(InvalidTokenError, %r{RSA-OAEP-256/A128GCM})
    end

    # The classic algorithm-confusion move: swap the signature for one the
    # verifier is willing to check with a key it already has.
    it 'refuses a token signed under another algorithm' do
      unexpected = encrypt(JWT.encode(claims, 'secret partagé', 'HS256'))

      expect { opener.open(unexpected) }.to raise_error(InvalidTokenError)
    end

    # Inflating what a stranger chose, before any signature is checked, is
    # both an algorithm we did not pick and a decompression bomb.
    it 'refuses a compressed token' do
      compressed = JWE.encrypt(sign(claims), decryption_key.public_key, alg: 'RSA-OAEP-256', enc: 'A256GCM', zip: 'DEF')

      expect { opener.open(compressed) }.to raise_error(InvalidTokenError, /DEF/)
    end

    it 'refuses a token with no signature at all' do
      expect { opener.open(encrypt(JWT.encode(claims, nil, 'none'))) }
        .to raise_error(InvalidTokenError)
    end
  end

  it 'refuses a token signed by a key the requester does not publish' do
    stranger = sign(claims, key: OpenSSL::PKey::EC.generate('prime256v1'))

    expect { opener.open(encrypt(stranger)) }.to raise_error(InvalidTokenError)
  end

  it 'refuses an expired token' do
    expect { opener.open(encrypt(sign(claims.merge('exp' => 1.minute.ago.to_i)))) }
      .to raise_error(InvalidTokenError)
  end

  it 'refuses a token encrypted for someone else' do
    for_a_stranger = JWE.encrypt(sign(claims), OpenSSL::PKey::RSA.generate(2048).public_key,
      alg: 'RSA-OAEP-256', enc: 'A256GCM')

    expect { opener.open(for_a_stranger) }.to raise_error(InvalidTokenError)
  end

  it 'refuses a token whose header is no JSON object' do
    expect { opener.open("#{Base64.urlsafe_encode64('[]', padding: false)}.x.x.x.x") }
      .to raise_error(InvalidTokenError, /en-tête/)
  end

  # OOTS-404, RG11: a key set that is not JSON is the requester's server, not
  # its token.
  it 'tells a key set that is not JSON apart from a bad token' do
    allow(fetcher).to receive(:call).and_raise(JSON::ParserError, "unexpected token at '<html>'")

    expect { opener.open(token) }.to raise_error(UnusableKeySetError)
  end

  it 'refuses something that is not a token' do
    expect { opener.open('pas un jeton') }.to raise_error(InvalidTokenError)
  end

  it 'refuses a token made only of separators' do
    expect { opener.open('..') }.to raise_error(InvalidTokenError)
  end

  # A compact JWE has five segments. Truncated, it fails inside the decryption
  # itself with `JWE::DecodeError` — a *sibling* of `JWE::InvalidData`, not a
  # subclass, so rescuing the latter alone let it escape as an unhandled 500.
  #
  # The header is kept intact on purpose: a token that fails the algorithm
  # check earlier never reaches the decryption, and would pass this example
  # without exercising anything.
  it 'refuses a truncated token, whose header alone would pass' do
    segments = token.split('.')
    truncated = segments.first(4).join('.')

    expect { opener.open(truncated) }.to raise_error(InvalidTokenError, /Jeton bénéficiaire invalide/)
  end

  # Required so the verifier knows which published key to check against, rather
  # than accepting a signature from any of them.
  it 'refuses a token that does not say which key signed it' do
    anonymous = JWT.encode(claims, signing_key, 'ES256')

    expect { opener.open(encrypt(anonymous)) }.to raise_error(InvalidTokenError, /kid/)
  end

  # RG4 to RG7 of OOTS-345: what makes the token usable once, by the requester
  # it names, at this deployment.
  describe 'the claims of the contract' do
    it 'names the requester, the token and its end' do
      opened = opener.open(token)

      expect(opened).to have_attributes(requester:, jti: claims['jti'], expires_at: Time.zone.at(claims['exp']))
      expect(requesters).to have_received(:find).with(requester.id)
    end

    it 'checks the signature against the keys of the requester the iss names' do
      opener.open(token)

      expect(fetcher).to have_received(:call).with(requester.jwks_url, force: anything, public_hosts_only: false)
    end

    # OOTS-401: a registration's requester has its keys read on a public host alone.
    it 'has the keys read on a public host alone where the requester asks it' do
      requester.public_hosts_only = true

      opener.open(token)

      expect(fetcher).to have_received(:call).with(requester.jwks_url, force: anything, public_hosts_only: true)
    end

    it 'reads the keys again for an unknown kid, once a minute at most' do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::FileStore.new(Dir.mktmpdir))
      stranger = JWT::JWK.new(OpenSSL::PKey::EC.generate('prime256v1'))
      stub_request(:get, requester.jwks_url).to_return(body: { keys: [stranger.export] }.to_json)
      real_fetcher = JwksFetcher.new
      real_fetcher.call(requester.jwks_url)
      opener = described_class.new(requesters:, key_fetcher: real_fetcher)

      expect { opener.open(token) }.to raise_error(InvalidTokenError)
      expect(a_request(:get, requester.jwks_url)).to have_been_made.twice

      expect { opener.open(token) }.to raise_error(InvalidTokenError)
      expect(a_request(:get, requester.jwks_url)).to have_been_made.twice
    end

    %w[iss aud exp jti].each do |claim|
      it "refuses a token without #{claim}" do
        expect { opener.open(encrypt(sign(claims.except(claim)))) }.to raise_error(InvalidTokenError)
      end
    end

    it 'refuses a token addressed to another deployment' do
      expect { opener.open(encrypt(sign(claims.merge('aud' => 'https://autre.example')))) }
        .to raise_error(InvalidTokenError)
    end

    it 'refuses a token expiring more than five minutes ahead' do
      expect { opener.open(encrypt(sign(claims.merge('exp' => 10.minutes.from_now.to_i)))) }
        .to raise_error(InvalidTokenError, /5 minutes/)
    end

    it 'refuses a jti PostgreSQL could not keep' do
      expect { opener.open(encrypt(sign(claims.merge('jti' => "a\u0000b")))) }.to raise_error(InvalidTokenError, /jti/)
      expect { opener.open(encrypt(sign(claims.merge('jti' => 'a' * 256)))) }.to raise_error(InvalidTokenError, /jti/)
    end

    it 'refuses a jti that is no string' do
      expect { opener.open(encrypt(sign(claims.merge('jti' => 42)))) }.to raise_error(InvalidTokenError, /jti/)
    end

    # The service provider's own reference for its case, handed back with the
    # delivery and in the state of the exchange.
    it 'carries the reference the token gives' do
      expect(opener.open(encrypt(sign(claims.merge('reference' => 'dossier-2026/42')))).reference).to eq('dossier-2026/42')
    end

    it 'carries no reference when the token gives none' do
      expect(opener.open(token).reference).to be_nil
    end

    ['a' * 129, '', 'dossier-é', "dossier\n42", 42].each do |reference|
      it "refuses a reference of #{reference.inspect.truncate(20)}" do
        expect { opener.open(encrypt(sign(claims.merge('reference' => reference)))) }
          .to raise_error(InvalidTokenError, /reference/)
      end
    end

    it 'says the fake FranceConnect+ attested the beneficiary where the token says so' do
      expect(opener.open(encrypt(sign(claims.merge('fakeFranceConnect' => true)))).fake_france_connect).to be(true)
    end

    [nil, false, 'true', 1].each do |value|
      it "reads a fakeFranceConnect of #{value.inspect} as unsaid, without refusing it" do
        expect(opener.open(encrypt(sign(claims.merge('fakeFranceConnect' => value)))).fake_france_connect).to be(false)
      end
    end

    it 'admits a reference of 128 printable characters' do
      expect(opener.open(encrypt(sign(claims.merge('reference' => '~' * 128)))).reference).to eq('~' * 128)
    end

    it 'lets the directory say that the iss names nobody' do
      allow(requesters).to receive(:find).and_raise(EvidenceRequesterNotFound, 'inconnu')

      expect { opener.open(token) }.to raise_error(EvidenceRequesterNotFound)
    end
  end

  def token = encrypt(sign(claims))

  # The `kid` designates which of the published keys signed: the requester's
  # key set may hold several, and trying them in turn would accept a signature
  # from any of them.
  def sign(payload, key: signing_key)
    JWT.encode(payload, key, 'ES256', kid: JWT::JWK.new(key).export[:kid])
  end

  def encrypt(signed, alg: 'RSA-OAEP-256', enc: 'A256GCM')
    JWE.encrypt(signed, decryption_key.public_key, alg:, enc:)
  end
end
