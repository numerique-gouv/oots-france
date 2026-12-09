# Opens the call token a French service provider signs to read the state of
# an exchange it opened: a JWS **signed by the requester**, not encrypted, since
# it names nobody. The `iss` names the requester, the keys its registration
# declares authenticate it, and the optional `echange` narrows it to one
# exchange.
#
# The claims are those of the contract `docs/openapi.yml` describes, no TDD
# chapter governing them; chapter 1 §7.9 asks the national link for a
# protection « equivalent to or better than that provided by eDelivery Message
# Exchange ». No `jti`: a reading changes nothing, so the token may serve again
# until it expires.
class CallToken
  # Fixed here, and not read from the token: letting a token name the algorithm
  # used to open it is an algorithm-confusion surface where the attacker picks
  # the ground.
  SIGNATURE = BeneficiaryToken::SIGNATURE

  REQUIRED_CLAIMS = %w[iss aud exp].freeze
  LONGEST_VALIDITY = BeneficiaryToken::LONGEST_VALIDITY

  # `exchange_id` is nil when the token is narrowed to no exchange, which then
  # admits every exchange of its requester.
  Opened = Data.define(:requester, :exchange_id) do
    def admits?(asked) = exchange_id.nil? || exchange_id == asked
  end

  def initialize(requesters: Directories::EvidenceRequesters.new, key_fetcher: JwksFetcher.new, clock: Clock.new)
    @requesters = requesters
    @key_fetcher = key_fetcher
    @clock = clock
  end

  # Raises `EvidenceRequesterNotFound` where the `iss` names nobody registered,
  # and `InvalidTokenError` for anything else refused — a beneficiary token,
  # whose five segments no JWS decoding reads, included.
  def open(token)
    requester = requesters.find(announced_issuer(token))
    payload = verified_payload(token, requester)

    Opened.new(requester:, exchange_id: payload['echange'])
  # Narrow, because a `StandardError` here would also catch the call to the
  # requester's JWKS endpoint and blame their token for their server being down.
  rescue JWT::DecodeError, JSON::ParserError, OpenSSL::PKey::PKeyError, ArgumentError => e
    raise InvalidTokenError, I18n.t('clients.call_token.invalid', error: e.message)
  end

  private

  attr_reader :requesters, :key_fetcher, :clock

  # Read before the signature is checked, and only to know whose keys check it:
  # the verified decoding below requires the same `iss`.
  def announced_issuer(token)
    payload, = JWT.decode(token, nil, false)
    issuer = payload['iss'] if payload.is_a?(Hash)
    return issuer if issuer.is_a?(String) && issuer.present?

    raise InvalidTokenError, I18n.t('clients.call_token.claim_missing', claim: 'iss')
  end

  def verified_payload(token, requester)
    payload, = JWT.decode(token, nil, true,
      algorithms: SIGNATURE, jwks: key_set(requester), required_claims: REQUIRED_CLAIMS,
      iss: requester.id, verify_iss: true, aud: Settings.oots_france_url, verify_aud: true)

    reject_unusable_exchange(payload)
    reject_distant_expiry(payload)
    payload
  end

  # The gem checks that `exp` is not past; how far ahead it lies is ours to check.
  def reject_distant_expiry(payload)
    return if payload['exp'].is_a?(Numeric) && payload['exp'] <= (clock.now + LONGEST_VALIDITY).to_i

    raise InvalidTokenError, I18n.t('clients.call_token.long_lived', minutes: LONGEST_VALIDITY.in_minutes.to_i)
  end

  def reject_unusable_exchange(payload)
    return unless payload.key?('echange')
    return if payload['echange'].is_a?(String) && payload['echange'].present?

    raise InvalidTokenError, I18n.t('clients.call_token.exchange_unusable')
  end

  # A callback and not a resolved set: the verifier asks again with
  # `invalidate` when the `kid` is absent, which is what lets a requester
  # rotate its keys without waiting for our cache to expire.
  #
  # A key set that is not JSON is told apart here, where it is known to come
  # from the requester's server and not from its token.
  def key_set(requester)
    lambda do |options|
      key_fetcher.call(requester.jwks_url, force: options[:invalidate], public_hosts_only: requester.public_hosts_only)
    rescue JSON::ParserError
      raise UnusableKeySetError, I18n.t('clients.key_set_unreadable')
    end
  end
end
