require 'rails_helper'

# The fixtures are real answers captured on the acceptance environment, with
# the signature the Commission put on them: nothing here is hand-made, and a
# change in the mechanism would show up as these examples going red.
RSpec.describe CommonServicesSignature do
  subject(:signature) { described_class.new }

  let(:body_and_headers) { common_services_answer('eb_requirements_fr') }
  let(:body) { body_and_headers.first }
  let(:headers) { body_and_headers.last }

  def verify(body:, digest: headers['digest'], detached: headers['oots-response-sig'])
    signature.verify!(body:, digest:, signature: detached)
  end

  it 'accepts an answer signed by the Commission' do
    expect { verify(body:) }.not_to raise_error
  end

  # The signature covers the `digest` header, and the digest covers the body:
  # skipping the second half would let any body through under a signature that
  # checks out.
  it 'refuses a body the announced digest does not cover' do
    expect { verify(body: "#{body} ") }
      .to raise_error(CommonServicesError, /empreinte annoncée ne couvre pas/)
  end

  it 'refuses an answer carrying no digest at all' do
    expect { verify(body:, digest: nil) }
      .to raise_error(CommonServicesError, /empreinte annoncée ne couvre pas/)
  end

  # A digest recomputed over a substituted body, so the two halves agree with
  # each other but not with what was signed.
  it 'refuses a digest that is coherent with the body but was never signed' do
    forged = '<query:QueryResponse xmlns:query="urn:oasis:names:tc:ebxml-regrep:xsd:query:4.0"/>'
    digest = "SHA-256=#{Base64.strict_encode64(OpenSSL::Digest.digest('SHA256', forged))}"

    expect { verify(body: forged, digest:) }.to raise_error(CommonServicesError, /Signature invalide/)
  end

  # The flipped character stays in the base64 alphabet, so the signature keeps
  # its length: the failure is the cryptographic one, and asserting only that
  # would hide a future change sending it down the length check instead.
  it 'refuses a signature whose bytes have been altered' do
    flipped = encoded_signature.sub(/\A./) { |first| first == 'A' ? 'B' : 'A' }

    expect { verify(body:, detached: "#{protected_header}..#{flipped}") }
      .to raise_error(CommonServicesError, /Signature invalide/)
  end

  it 'refuses a signature whose length is not that of ES256' do
    expect { verify(body:, detached: "#{protected_header}..#{Base64.urlsafe_encode64('court', padding: false)}") }
      .to raise_error(CommonServicesError, /taille inattendue/)
  end

  # `Base64.decode64` never raises, so a corrupt entry reaches OpenSSL, which
  # does — and would escape as a 500 rather than a structured refusal.
  it 'refuses a certificate chain it cannot parse' do
    expect { verify(body:, detached: detached_with(x5c: ['pas-un-certificat'])) }
      .to raise_error(CommonServicesError, /Certificat illisible/)
  end

  it 'refuses an answer whose chain is empty' do
    expect { verify(body:, detached: detached_with(x5c: [])) }
      .to raise_error(CommonServicesError, /ne contient aucun certificat/)
  end

  it 'refuses base64 it cannot decode in the signature itself' do
    expect { verify(body:, detached: "#{protected_header}..!!!") }
      .to raise_error(CommonServicesError, /Base64 illisible/)
  end

  it 'refuses a signature carrying its payload instead of pointing at it' do
    header = { alg: 'ES256', b64: true, x5c: [] }
    encoded = Base64.urlsafe_encode64(header.to_json, padding: false)

    expect { verify(body:, detached: "#{encoded}.charge.signature") }
      .to raise_error(CommonServicesError, /mécanisme HttpHeaders/)
  end

  # The four conditions are one `&&`, so a single negative case only ever
  # reaches the first: each of the others needs its own, or removing any of
  # them would go unnoticed.
  it 'refuses a signature whose payload is declared base64-encoded' do
    expect { verify(body:, detached: detached_with(b64: true)) }
      .to raise_error(CommonServicesError, /mécanisme HttpHeaders/)
  end

  # `detached_with` leaves the middle segment empty by default, so without this
  # the first of the four conditions is the one no negative case ever reaches.
  it 'refuses a signature whose middle segment is not empty' do
    expect { verify(body:, detached: detached_with(payload: 'une-charge')) }
      .to raise_error(CommonServicesError, /mécanisme HttpHeaders/)
  end

  it 'refuses a signature signed under another JAdES mechanism' do
    expect { verify(body:, detached: detached_with(sigD: { 'mId' => 'http://ailleurs', 'pars' => ['digest'] })) }
      .to raise_error(CommonServicesError, /mécanisme HttpHeaders/)
  end

  it 'refuses a signature covering headers other than the digest' do
    mechanism = { 'mId' => CommonServicesSignature::JADES_MECHANISM, 'pars' => %w[digest date] }

    expect { verify(body:, detached: detached_with(sigD: mechanism)) }
      .to raise_error(CommonServicesError, /mécanisme HttpHeaders/)
  end

  it 'refuses an algorithm the specification does not admit here' do
    encoded = Base64.urlsafe_encode64({ alg: 'none' }.to_json, padding: false)

    expect { verify(body:, detached: "#{encoded}..") }
      .to raise_error(CommonServicesError, /Algorithme de signature inattendu/)
  end

  it 'refuses an unreadable signature header' do
    expect { verify(body:, detached: 'pas-un-jws') }
      .to raise_error(CommonServicesError, /En-tête de signature illisible/)
  end

  # A valid signature by a certificate nobody trusts proves only that somebody
  # signed. The store is what ties it to the Commission.
  it 'refuses a chain the trust store does not anchor' do
    elsewhere = Tempfile.new(['ailleurs', '.pem'])
    elsewhere.write(unrelated_authority)
    elsewhere.flush

    expect { described_class.new(trust_store_path: elsewhere.path).verify!(body:, **signed_headers) }
      .to raise_error(CommonServicesError, /truststore/)
  ensure
    elsewhere&.close!
  end

  # One store per environment is what keeps the acceptance root — a distinct
  # certificate, whose CN carries the « test » suffix — from vouching for
  # anything in production: a single combined store would accept this very
  # fixture there.
  it 'refuses an acceptance answer against the production trust store' do
    production = Rails.root.join('config/certificats/services_communs_prod.pem').to_s

    expect { described_class.new(trust_store_path: production).verify!(body:, **signed_headers) }
      .to raise_error(CommonServicesError, /truststore/)
  end

  it 'names a trust store it cannot read as a deployment fault' do
    empty = Tempfile.new(['vide', '.pem'])

    expect { described_class.new(trust_store_path: empty.path).verify!(body:, **signed_headers) }
      .to raise_error(ConfigurationError, /Truststore des annuaires illisible/)
  ensure
    empty&.close!
  end

  it 'refuses an algorithm chapter 3.6.2 does not name' do
    expect { verify(body:, detached: detached_with(alg: 'RS256')) }
      .to raise_error(CommonServicesError, /Algorithme de signature inattendu : RS256/)
  end

  it 'refuses a digest under an algorithm it does not know' do
    digest = "MD5=#{Base64.strict_encode64(OpenSSL::Digest.digest('MD5', body))}"

    expect { verify(body:, digest:) }.to raise_error(CommonServicesError, /empreinte annoncée ne couvre pas/)
  end

  # Italy runs its own instances and signs under EdDSA, with a SHA-512 digest
  # and a self-signed certificate its acceptance instance declares. The capture
  # is its refusal of the interface version this client asks for.
  describe 'an answer of the Italian acceptance instance' do
    subject(:signature) { described_class.new(trust_store_path: italian, signer_unit: nil) }

    let(:italian) { Rails.root.join('config/certificats/services_communs_it_acc.pem').to_s }
    let(:body_and_headers) { common_services_answer('eb_version_refusal_it') }

    it 'accepts it against the certificate declared for Italy' do
      expect { verify(body:) }.not_to raise_error
    end

    it 'refuses a body its SHA-512 digest does not cover' do
      expect { verify(body: body.sub('Failure', 'Success')) }
        .to raise_error(CommonServicesError, /empreinte annoncée ne couvre pas/)
    end

    it 'refuses a signature whose bytes have been altered' do
      flipped = encoded_signature.sub(/\A./) { |first| first == 'A' ? 'B' : 'A' }

      expect { verify(body:, detached: "#{protected_header}..#{flipped}") }
        .to raise_error(CommonServicesError, /Signature invalide/)
    end

    it 'refuses a signature covering headers other than the digest' do
      mechanism = { 'mId' => CommonServicesSignature::JADES_MECHANISM, 'pars' => %w[digest date] }

      expect { verify(body:, detached: detached_with(sigD: mechanism)) }
        .to raise_error(CommonServicesError, /mécanisme HttpHeaders/)
    end

    it 'refuses a signature carrying its payload' do
      expect { verify(body:, detached: detached_with(payload: 'une-charge')) }
        .to raise_error(CommonServicesError, /mécanisme HttpHeaders/)
    end

    it 'refuses it announced under ES256, its key being Ed25519' do
      expect { verify(body:, detached: detached_with(alg: 'ES256')) }
        .to raise_error(CommonServicesError, /Signature invalide/)
    end

    it 'refuses it against the trust store of the Commission' do
      expect { described_class.new.verify!(body:, **signed_headers) }
        .to raise_error(CommonServicesError, /truststore/)
    end

    # Self-signed is an anchor only for the certificate declared: any other one
    # proves only that somebody signed.
    it 'refuses an answer another self-signed Ed25519 certificate signed' do
      key = OpenSSL::PKey.generate_key('ED25519')
      certificate = self_signed(key, OpenSSL::X509::Name.parse('/C=IT/O=AgID/CN=ed25519')).sign(key, nil)
      digest = "SHA-512=#{Base64.strict_encode64(OpenSSL::Digest.digest('SHA512', body))}"
      header = JSON.parse(Base64.urlsafe_decode64(protected_header + ('=' * (-protected_header.length % 4))))
        .merge('x5c' => [Base64.strict_encode64(certificate.to_der)])
      encoded = Base64.urlsafe_encode64(header.to_json, padding: false)
      signed = Base64.urlsafe_encode64(key.sign(nil, "#{encoded}.digest: #{digest}"), padding: false)

      expect { verify(body:, digest:, detached: "#{encoded}..#{signed}") }
        .to raise_error(CommonServicesError, /truststore/)
    end
  end

  # OOTS-337: its answer to the requirements query, under `oots-cs:v1.2`.
  describe 'an answer of the Italian production instance' do
    let(:italian) { Rails.root.join('config/certificats/services_communs_it_prod.pem').to_s }
    let(:body_and_headers) { common_services_answer('eb_requirements_it_prod_v12') }

    # CA7
    it 'accepts it against the certificate declared for Italy in production' do
      expect { described_class.new(trust_store_path: italian, signer_unit: nil).verify!(body:, **signed_headers) }.not_to raise_error
    end

    it 'refuses it against the certificate of the Italian acceptance instance' do
      acceptance = Rails.root.join('config/certificats/services_communs_it_acc.pem').to_s

      expect { described_class.new(trust_store_path: acceptance).verify!(body:, **signed_headers) }
        .to raise_error(CommonServicesError, /truststore/)
    end

    # CA7: a query naming France is verified against the Commission's store.
    it "refuses it against the Commission's production trust store" do
      production = Rails.root.join('config/certificats/services_communs_prod.pem').to_s

      expect { described_class.new(trust_store_path: production).verify!(body:, **signed_headers) }
        .to raise_error(CommonServicesError, /truststore/)
    end

    # CA8
    it 'refuses an answer another self-signed Ed25519 certificate signed' do
      key = OpenSSL::PKey.generate_key('ED25519')
      certificate = self_signed(key, OpenSSL::X509::Name.parse('/C=IT/O=AgID/CN=ed25519')).sign(key, nil)
      digest = "SHA-512=#{Base64.strict_encode64(OpenSSL::Digest.digest('SHA512', body))}"
      header = JSON.parse(Base64.urlsafe_decode64(protected_header + ('=' * (-protected_header.length % 4))))
        .merge('x5c' => [Base64.strict_encode64(certificate.to_der)])
      encoded = Base64.urlsafe_encode64(header.to_json, padding: false)
      signed = Base64.urlsafe_encode64(key.sign(nil, "#{encoded}.digest: #{digest}"), padding: false)

      expect { described_class.new(trust_store_path: italian, signer_unit: nil).verify!(body:, digest:, signature: "#{encoded}..#{signed}") }
        .to raise_error(CommonServicesError, /truststore/)
    end

    # CA6
    it 'is checked against the certificate whose thumbprint was read' do
      thumbprint = Base64.urlsafe_encode64(OpenSSL::Digest.digest('SHA256', OpenSSL::X509::Certificate.new(File.read(italian)).to_der),
        padding: false)

      expect(thumbprint).to eq('ZdqOFJowLO6VkSPXIvoZUR4MVCLuqMjFgArNeaJ5W8U')
    end
  end

  it 'refuses an EdDSA signature by a trusted key that is not an EdDSA one' do
    key = OpenSSL::PKey::EC.generate('prime256v1')
    certificate = self_signed(key, OpenSSL::X509::Name.parse('/CN=Clé EC de confiance')).sign(key, OpenSSL::Digest.new('SHA256'))
    store = Tempfile.new(['ec', '.pem'])
    store.write(certificate.to_pem)
    store.flush

    expect {
      described_class.new(trust_store_path: store.path, signer_unit: nil)
        .verify!(body:, digest: headers['digest'],
          signature: detached_with(alg: 'EdDSA', x5c: [Base64.strict_encode64(certificate.to_der)]))
    }.to raise_error(CommonServicesError, /pas une clé EdDSA/)
  ensure
    store&.close!
  end

  # OOTS-376: the Commission's trust stores are roots, under which any of its
  # certificates verifies; only the unit tells the sealing one of OOTS apart.
  describe 'the unit of the certificate that signed' do
    let(:root_key) { OpenSSL::PKey::EC.generate('prime256v1') }
    let(:root) { authority(root_key, OpenSSL::X509::Name.parse('/CN=Racine de fortune')) }
    let(:trust_store) do
      Tempfile.new(['racine', '.pem']).tap do |file|
        file.write(root.to_pem)
        file.flush
      end
    end

    after { trust_store.close! }

    def signed_under_root(subject, signer_unit: CommonServicesInstance::COMMISSION_SIGNER_UNIT)
      key = OpenSSL::PKey::EC.generate('prime256v1')

      described_class.new(trust_store_path: trust_store.path, signer_unit:)
        .verify!(body:, digest: headers['digest'], signature: es256_detached(key, issued_under_root(key, subject)))
    end

    def issued_under_root(key, subject)
      self_signed(key, OpenSSL::X509::Name.parse(subject)).tap do |leaf|
        leaf.issuer = root.subject
        leaf.sign(root_key, OpenSSL::Digest.new('SHA256'))
      end
    end

    # CA2
    it 'refuses a leaf the same root issued for another use' do
      expect { signed_under_root('/C=BE/O=European Commission/CN=Autre usage') }
        .to raise_error(CommonServicesError,
          /sujet « C=BE, O=European Commission, CN=Autre usage » ne contient pas l'unité « OOTS »/)
    end

    it 'accepts a leaf of the same root carrying the unit OOTS' do
      expect { signed_under_root('/C=BE/OU=OOTS/O=European Commission/CN=EC-OOTS-CS') }.not_to raise_error
    end

    it 'accepts one unit among several' do
      expect { signed_under_root('/C=BE/OU=Autre/OU=OOTS/O=European Commission/CN=EC-OOTS-CS') }.not_to raise_error
    end

    it 'refuses a unit that only contains OOTS' do
      expect { signed_under_root('/C=BE/OU=OOTS-TEST/O=European Commission/CN=EC-OOTS-CS') }
        .to raise_error(CommonServicesError, /ne contient pas l'unité « OOTS »/)
    end

    context 'when the root itself carries the unit OOTS' do
      let(:root) { authority(root_key, OpenSSL::X509::Name.parse('/OU=OOTS/CN=Racine de fortune')) }

      it 'still refuses a leaf without it' do
        expect { signed_under_root('/C=BE/O=European Commission/CN=Autre usage') }
          .to raise_error(CommonServicesError, /ne contient pas l'unité « OOTS »/)
      end
    end

    it 'checks no unit for an instance whose certificates are pinned' do
      expect { signed_under_root('/C=BE/O=European Commission/CN=Autre usage', signer_unit: nil) }.not_to raise_error
    end
  end

  # OOTS-376, CA5: the Commission's production instance, which signs under ES256.
  describe 'an answer of the Commission production instance' do
    let(:production) { Rails.root.join('config/certificats/services_communs_prod.pem').to_s }
    let(:body_and_headers) { common_services_answer('eb_requirements_t3_ro_prod') }

    it 'accepts it against the production trust store, its leaf carrying the unit OOTS' do
      expect { described_class.new(trust_store_path: production).verify!(body:, **signed_headers) }.not_to raise_error
    end

    it 'refuses it against the acceptance trust store' do
      acceptance = Rails.root.join('config/certificats/services_communs_acc.pem').to_s

      expect { described_class.new(trust_store_path: acceptance).verify!(body:, **signed_headers) }
        .to raise_error(CommonServicesError, /truststore/)
    end
  end

  # CA4: what the instance declares for Italy lets its own certificate, which
  # carries no unit OOTS, sign.
  it 'accepts the Italian production answer with the unit its instance declares' do
    italian = Rails.root.join('config/certificats/services_communs_it_prod.pem').to_s
    body, headers = common_services_answer('eb_requirements_it_prod_v12')
    signer_unit = CommonServicesInstance.new(CommonServicesInstance::EVIDENCE_BROKER, environment: 'prod', country: 'IT').signer_unit

    expect {
      described_class.new(trust_store_path: italian, signer_unit:)
        .verify!(body:, digest: headers['digest'], signature: headers['oots-response-sig'])
    }.not_to raise_error
  end

  it 'carries the Italian acceptance certificate whose thumbprint was read' do
    pem = Rails.root.join('config/certificats/services_communs_it_acc.pem').read
    thumbprint = Base64.urlsafe_encode64(OpenSSL::Digest.digest('SHA256', OpenSSL::X509::Certificate.new(pem).to_der),
      padding: false)

    expect(thumbprint).to eq('iTS6fHE-FnA4IacxcWEmHPs3okMqqASw6Z48SQQeAVQ')
  end

  def signed_headers = { digest: headers['digest'], signature: headers['oots-response-sig'] }

  def protected_header = headers['oots-response-sig'].split('.').first

  def encoded_signature = headers['oots-response-sig'].split('.').last

  # The real protected header, with one field replaced: everything up to the
  # chain stays exactly as the Commission signed it.
  def detached_with(payload: '', **changes)
    decoded = JSON.parse(Base64.urlsafe_decode64(protected_header + ('=' * (-protected_header.length % 4))))
    rebuilt = Base64.urlsafe_encode64(decoded.merge(changes.transform_keys(&:to_s)).to_json, padding: false)

    [rebuilt, payload, encoded_signature].join('.')
  end

  def unrelated_authority
    key = OpenSSL::PKey::RSA.new(2048)

    self_signed(key, OpenSSL::X509::Name.parse('/CN=Autorité sans rapport')).sign(key, OpenSSL::Digest.new('SHA256'))
      .to_pem
  end

  def authority(key, name)
    self_signed(key, name).tap do |certificate|
      extensions = OpenSSL::X509::ExtensionFactory.new(certificate, certificate)
      certificate.add_extension(extensions.create_extension('basicConstraints', 'CA:TRUE', true))
      certificate.sign(key, OpenSSL::Digest.new('SHA256'))
    end
  end

  # The real protected header, its chain replaced by `leaf` and signed again
  # under ES256 by `key`: JWS carries the two coordinates raw where OpenSSL
  # writes them as DER.
  def es256_detached(key, leaf)
    header = decoded_protected_header.merge('alg' => 'ES256', 'x5c' => [Base64.strict_encode64(leaf.to_der)])
    encoded = Base64.urlsafe_encode64(header.to_json, padding: false)

    "#{encoded}..#{Base64.urlsafe_encode64(raw_es256(key, "#{encoded}.digest: #{headers['digest']}"), padding: false)}"
  end

  def raw_es256(key, signed)
    OpenSSL::ASN1.decode(key.sign('SHA256', signed)).value.map { it.value.to_s(2).rjust(32, "\0") }.join
  end

  def decoded_protected_header = JSON.parse(Base64.urlsafe_decode64(protected_header + ('=' * (-protected_header.length % 4))))

  def self_signed(key, name)
    OpenSSL::X509::Certificate.new.tap do |certificate|
      certificate.subject = certificate.issuer = name
      certificate.serial = 1
      certificate.version = 2
      certificate.not_before = 1.day.ago
      certificate.not_after = 1.day.from_now
      certificate.public_key = key
    end
  end
end
