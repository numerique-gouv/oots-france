# The keys the requester's registration declares attest the sender, never its
# standing to act for the beneficiary declared. Stub, tracked as OOTS-58.
#
# The claims that make it usable once are those of the contract
# `docs/openapi.yml` describes, no TDD chapter governing them. Chapter 1 §7.9
# asks the national link for a protection « equivalent to or better than that
# provided by eDelivery Message Exchange ».
class BeneficiaryToken
  # Fixed here, and not read from the token: letting a token name the algorithm
  # used to open it is an algorithm-confusion surface where the attacker picks
  # the ground.
  KEY_MANAGEMENT = 'RSA-OAEP-256'.freeze
  CONTENT_ENCRYPTION = 'A256GCM'.freeze
  SIGNATURE = ['ES256'].freeze

  REQUIRED_CLAIMS = %w[iss aud exp jti].freeze
  LONGEST_VALIDITY = 5.minutes
  LONGEST_JTI = 255

  # Printable ASCII and bounded, so that the `Oots-Signature` header carrying it
  # keeps a known size.
  REFERENCE = /\A[\x20-\x7E]{1,128}\z/

  Opened = Data.define(:requester, :beneficiary, :jti, :expires_at, :reference, :fake_france_connect)

  # FranceConnect+ publishes the sex of a European user in the lower case of the
  # eIDAS SAML attribute, where `Gender-CodeList` codes it capitalised.
  GENDERS = NaturalPerson::GENDERS.index_by(&:downcase).freeze

  def initialize(requesters: Directories::EvidenceRequesters.new, key_fetcher: JwksFetcher.new, clock: Clock.new)
    @requesters = requesters
    @key_fetcher = key_fetcher
    @clock = clock
  end

  def open(encrypted_token)
    signed_token = decrypt(encrypted_token)
    requester = requesters.find(announced_issuer(signed_token))
    payload = verified_payload(signed_token, requester)

    opened(requester, payload)
  rescue InvalidTokenError, EvidenceRequesterNotFound
    raise
  # Narrow, because a `StandardError` here would also catch the call to the
  # requester's JWKS endpoint and blame their token for their server being
  # down. Exhaustive, because `JWE::DecodeError`, `BadCEK` and
  # `NotImplementedError` are **siblings** of `InvalidData`, not subclasses,
  # and `ArgumentError` is what `invalid base64` raises.
  rescue JWT::DecodeError, JWE::InvalidData, JWE::DecodeError, JWE::BadCEK,
         JWE::NotImplementedError, JSON::ParserError, OpenSSL::PKey::PKeyError,
         ArgumentError => e
    raise InvalidTokenError, I18n.t('clients.beneficiary_token.invalid', error: e.message)
  end

  private

  attr_reader :requesters, :key_fetcher, :clock

  def opened(requester, payload)
    Opened.new(requester:, beneficiary: beneficiary(payload), jti: payload['jti'], expires_at: Time.zone.at(payload['exp']),
      reference: payload['reference'], fake_france_connect: payload['fakeFranceConnect'] == true)
  end

  def beneficiary(payload)
    NaturalPerson.new(
      level_of_assurance: payload['levelOfAssurance'],
      family_name: payload['familyName'],
      given_name: payload['givenName'],
      date_of_birth: payload['dateOfBirth'],
      eidas_identifier: payload['eidasIdentifier'],
      place_of_birth: payload['placeOfBirth'],
      gender: gender(payload['gender']),
    ).validate!(:token_beneficiary, error: InvalidTokenError)
  end

  # Refused here, where `NaturalPerson` admits everything `Gender-CodeList`
  # publishes, since a correspondent may write the eIDAS2 profile in a request
  # it sends us. Chapter 2.1 puts what leaves France in the eIDAS profile, and
  # `sdg:Gender` carries no attribute that names which profile it follows.
  def gender(announced)
    return if announced.nil?

    GENDERS.fetch(announced) do
      raise(InvalidTokenError,
        I18n.t('clients.beneficiary_token.gender', value: announced, admitted: GENDERS.keys.join(', ')))
    end
  end

  # Read before the signature is checked, and only to know whose keys check it:
  # the verified decoding below requires the same `iss`.
  def announced_issuer(signed_token)
    payload, = JWT.decode(signed_token, nil, false)
    issuer = payload['iss'] if payload.is_a?(Hash)
    return issuer if issuer.is_a?(String) && issuer.present?

    raise InvalidTokenError, I18n.t('clients.beneficiary_token.claim_missing', claim: 'iss')
  end

  def verified_payload(signed_token, requester)
    payload, = JWT.decode(signed_token, nil, true,
      algorithms: SIGNATURE, jwks: key_set(requester), required_claims: REQUIRED_CLAIMS,
      iss: requester.id, verify_iss: true, aud: Settings.oots_france_url, verify_aud: true)

    reject_unusable(payload)
    payload
  end

  # The gem checks that `exp` is not past; how far ahead it lies, and what the
  # `jti` is, are ours to check.
  def reject_unusable(payload)
    reject_unusable_jti(payload['jti'])
    reject_unusable_reference(payload)
    return if payload['exp'].is_a?(Numeric) && payload['exp'] <= (clock.now + LONGEST_VALIDITY).to_i

    raise InvalidTokenError, I18n.t('clients.beneficiary_token.long_lived', minutes: LONGEST_VALIDITY.in_minutes.to_i)
  end

  # Kept, and indexed, by PostgreSQL: no NUL, and short enough for a B-tree row.
  def reject_unusable_jti(jti)
    raise InvalidTokenError, I18n.t('clients.beneficiary_token.claim_missing', claim: 'jti') unless jti.is_a?(String) && jti.present?
    return if jti.length <= LONGEST_JTI && jti.exclude?("\0")

    raise InvalidTokenError, I18n.t('clients.beneficiary_token.jti_unusable', longest: LONGEST_JTI)
  end

  def reject_unusable_reference(payload)
    return unless payload.key?('reference')
    return if payload['reference'].is_a?(String) && payload['reference'].match?(REFERENCE)

    raise InvalidTokenError, I18n.t('clients.beneficiary_token.reference_unusable')
  end

  # A callback and not a resolved set: the verifier asks again with
  # `invalidate` when the `kid` is absent, which is what lets a requester
  # rotate its keys without waiting for our cache to expire.
  #
  # A key set that is not JSON is told apart here, where it is known to come
  # from the requester's server and not from its token.
  def key_set(requester)
    lambda do |options|
      RequesterKeySet.reading(requester.jwks_url) do
        key_fetcher.call(requester.jwks_url, force: options[:invalidate], public_hosts_only: requester.public_hosts_only)
      end
    end
  end

  def decrypt(encrypted_token)
    header = JSON.parse(JWE::Base64.jwe_decode(encrypted_token.split('.').first.to_s))
    reject_unless_expected(header)

    JWE.decrypt(encrypted_token, private_key)
  end

  # Before decrypting, not after: the point is never to run an algorithm we
  # did not choose.
  def reject_unless_expected(header)
    raise InvalidTokenError, I18n.t('clients.beneficiary_token.header_unreadable') unless header.is_a?(Hash)
    raise InvalidTokenError, I18n.t('clients.beneficiary_token.compressed', zip: header['zip']) if header.key?('zip')
    return if header['alg'] == KEY_MANAGEMENT && header['enc'] == CONTENT_ENCRYPTION

    raise InvalidTokenError,
      I18n.t('clients.beneficiary_token.unexpected_algorithms',
        announced: "#{header['alg']}/#{header['enc']}",
        expected: "#{KEY_MANAGEMENT}/#{CONTENT_ENCRYPTION}")
  end

  def private_key = JWT::JWK.new(Settings.private_key_jwk).signing_key
end
