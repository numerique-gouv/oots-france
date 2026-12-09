# Checks the detached signature a Common Service puts on its answers.
#
# Chapter 3.6.2 carries it in the `oots-response-sig` header as a JWS with no
# payload, following the JAdES `HttpHeaders` mechanism: what is signed is not
# the body but the `digest` header, which in turn covers the body. Both halves
# therefore have to be checked, and in that order.
#
# This is the only thing attesting which instance answered — the Commission's
# or a member state's own (chapter 3.4 §2), each anchored in the certificates
# `CommonServicesInstance#certificates` declares for it. The specification
# places it above the transport on purpose, because chapter 3.4 invites a
# caching proxy that terminates TLS.
class CommonServicesSignature
  SIGNED_HEADER = 'digest'.freeze
  JADES_MECHANISM = 'http://uri.etsi.org/19182/HttpHeaders'.freeze

  # Chapter 3.6.2 §2.7 leaves the digest algorithm to RFC 3230.
  DIGEST_ALGORITHMS = { 'SHA-256' => 'SHA256', 'SHA-512' => 'SHA512' }.freeze

  # Chapter 3.6.2 §2.7: EdDSA « SHOULD be used », ES256 « MAY be used ».
  EDDSA = 'EdDSA'.freeze
  ES256 = 'ES256'.freeze
  ALGORITHMS = [EDDSA, ES256].freeze

  # EdDSA « using one of the curves defined in RFC7748 », Ed25519 or Ed448. The
  # chapter has the signer set `crv`, which Italy omits: the curve is read from
  # the key of the certificate instead.
  EDDSA_KEYS = %w[ED25519 ED448].freeze
  COORDINATE_SIZE = 32

  # `signer_unit` defaults to the unit expected under the default trust store,
  # the Commission's; `nil` checks no unit.
  def initialize(trust_store_path: nil, signer_unit: CommonServicesInstance::COMMISSION_SIGNER_UNIT)
    @trust_store_path = trust_store_path
    @signer_unit = signer_unit
  end

  def verify!(body:, digest:, signature:)
    reject_unless_digest_covers(body, digest)

    protected_header, payload, encoded = split(signature)
    header = decode_header(protected_header)
    reject_unless_detached(header, payload)

    # The JAdES `HttpHeaders` mechanism signs the header as it travels, in the
    # `name: value` form of Signing HTTP Messages — lowercase, one space. The
    # unspaced form verifies against nothing.
    signed = "#{protected_header}.#{SIGNED_HEADER}: #{digest}"
    return if verified?(header['alg'], signing_key(header), decode(encoded), signed)

    raise CommonServicesError, I18n.t('clients.common_services_signature.invalid')
  end

  private

  def reject_unless_digest_covers(body, digest)
    algorithm, = digest.to_s.split('=', 2)
    function = DIGEST_ALGORITHMS[algorithm]
    return if function && digest == "#{algorithm}=#{Base64.strict_encode64(OpenSSL::Digest.digest(function, body.to_s))}"

    raise CommonServicesError, I18n.t('clients.common_services_signature.digest_mismatch')
  end

  def reject_unless_detached(header, payload)
    raise CommonServicesError, I18n.t('clients.common_services_signature.unexpected_algorithm', alg: header['alg']) unless ALGORITHMS.include?(header['alg'])

    return if payload.empty? && header['b64'] == false &&
              header.dig('sigD', 'mId') == JADES_MECHANISM && header.dig('sigD', 'pars') == [SIGNED_HEADER]

    raise CommonServicesError, I18n.t('clients.common_services_signature.not_http_headers')
  end

  def verified?(algorithm, key, raw, signed)
    return key.verify('SHA256', der(raw), signed) if algorithm == ES256

    raise CommonServicesError, I18n.t('clients.common_services_signature.not_eddsa_key') unless eddsa_key?(key)

    key.verify(nil, raw, signed)
  rescue OpenSSL::PKey::PKeyError
    false
  end

  def eddsa_key?(key) = key.respond_to?(:oid) && key.oid.upcase.in?(EDDSA_KEYS)

  # The chain travels in `x5c`, leaf first. Verifying it against the trust
  # store is what makes the signature mean anything: a valid signature by an
  # unknown certificate proves only that somebody signed.
  def signing_key(header)
    chain = certificates(header)
    raise CommonServicesError, I18n.t('clients.common_services_signature.no_certificate') if chain.empty?

    leaf, *intermediates = chain
    raise CommonServicesError, I18n.t('clients.common_services_signature.certificate_rejected', error: store.error_string) unless store.verify(leaf, intermediates)

    reject_unless_signer_unit(leaf.subject)
    leaf.public_key
  end

  # A subject may carry several units: one equal to the expected one is enough.
  def reject_unless_signer_unit(subject)
    return if @signer_unit.nil?

    entries = subject.to_a
    return if entries.any? { |name, value| name == 'OU' && value == @signer_unit }

    raise CommonServicesError, I18n.t('clients.common_services_signature.certificate_outside_unit',
      subject: entries.map { |name, value| "#{name}=#{value}" }.join(', '), unit: @signer_unit)
  end

  # A trust store that cannot be read is a deployment fault, not a directory
  # misbehaving: without this it would surface as a bare OpenSSL error on the
  # first request rather than as something an operator can act on.
  def store
    path = @trust_store_path || CommonServicesInstance.commission_certificates(Settings.common_services_environment)

    @store ||= OpenSSL::X509::Store.new.tap { |built| built.add_file(path) }
  rescue OpenSSL::X509::StoreError, SystemCallError => e
    raise ConfigurationError, I18n.t('clients.common_services_signature.trust_store_unreadable', path:, error: e.message)
  end

  def split(signature)
    parts = signature.to_s.split('.', -1)
    raise CommonServicesError, I18n.t('clients.common_services_signature.header_unreadable') if parts.size != 3

    parts
  end

  def decode_header(protected_header)
    JSON.parse(decode(protected_header))
  rescue JSON::ParserError => e
    raise CommonServicesError, I18n.t('clients.common_services_signature.header_unreadable_detail', error: e.message)
  end

  # Everything a correspondent chose arrives here as bytes to be decoded, and
  # every decoder below raises its own class on malformed input. Left to
  # travel, those would escape the structured failures the interactors expect
  # and surface as a 500 — on the one path whose job is to reject.
  def certificates(header)
    Array(header['x5c']).map { |encoded| OpenSSL::X509::Certificate.new(Base64.decode64(encoded)) }
  rescue OpenSSL::X509::CertificateError => e
    raise CommonServicesError, I18n.t('clients.common_services_signature.certificate_unreadable', error: e.message)
  end

  def decode(value)
    Base64.urlsafe_decode64(value + ('=' * (-value.length % 4)))
  rescue ArgumentError => e
    raise CommonServicesError, I18n.t('clients.common_services_signature.base64_unreadable', error: e.message)
  end

  # OpenSSL wants an ASN.1 sequence; JWS carries the two coordinates raw.
  def der(raw)
    raise CommonServicesError, I18n.t('clients.common_services_signature.unexpected_size') if raw.bytesize != COORDINATE_SIZE * 2

    integers = raw.unpack('a32a32').map { |half| OpenSSL::ASN1::Integer.new(OpenSSL::BN.new(half, 2)) }

    OpenSSL::ASN1::Sequence.new(integers).to_der
  end
end
