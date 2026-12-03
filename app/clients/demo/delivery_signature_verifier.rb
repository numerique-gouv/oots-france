module Demo
  # Checks the `Oots-Signature` header of a delivery as any service provider
  # checks it: against the key `/auth/cles_publiques` publishes under
  # `use: sig`, named by the `kid` of its header, in the one algorithm the
  # contract signs with; then the digest it signs against the body received, and
  # the exchange and conversation it signs against those of the address —
  # without which a delivery signed for one exchange could be replayed under
  # another. Raises `Refused` for what the sender is answerable for,
  # `UnusableKeySetError` for a key set this side cannot read.
  #
  # Read from the route rather than from `Settings`, for the reason
  # `BeneficiaryTokenWriter` reads its key there: the demonstration exercises
  # the publishing route, and a broken one shows.
  class DeliverySignatureVerifier
    class Refused < StandardError; end

    def initialize(key_fetcher: JwksFetcher.new)
      @key_fetcher = key_fetcher
    end

    # `Faraday::Error` travels on: a key set out of reach is no fault of the
    # sender's.
    def call(signature, body:, exchange_id:, conversation_id:)
      expected = { 'empreinte' => DeliverySignature.digest(body), 'echange' => exchange_id,
                   'conversation' => conversation_id }
      payload = verified_payload(signature)
      differing = expected.reject { |claim, value| payload[claim] == value }.keys
      return payload if differing.empty?

      raise Refused, I18n.t('clients.demo.delivery_signature_verifier.mismatched', claims: differing.join(', '))
    end

    private

    attr_reader :key_fetcher

    # A callback rather than a set: the decoder asks again with `invalidate` for
    # a `kid` the cached set lacks, which is what lets a newly published key be
    # read before the cache of `JwksFetcher` expires.
    def verified_payload(signature)
      keys = ->(options) { signing_keys(force: options[:invalidate]) }
      payload, = JWT.decode(signature.to_s, nil, true, algorithms: BeneficiaryToken::SIGNATURE, jwks: keys)
      raise Refused, I18n.t('clients.demo.delivery_signature_verifier.payload_unreadable') unless payload.is_a?(Hash)

      payload
    rescue JWT::DecodeError => e
      raise Refused, e.message
    end

    # Only the keys published to verify with: the one published to encrypt for
    # proves nothing of a sender. A set publishing none is read once more past
    # the cache, then said unusable — no sender is answerable for it.
    def signing_keys(force: false)
      keys = published_signing_keys(force:)
      keys = published_signing_keys(force: true) if keys.none? && !force
      return keys if keys.any?

      raise UnusableKeySetError, I18n.t('clients.demo.delivery_signature_verifier.no_key', url: key_set_url)
    end

    # Rescued broadly, for the reason `BeneficiaryTokenWriter#read_key` gives:
    # what an unusable published set raises shares no common parent.
    def published_signing_keys(force:)
      key_fetcher.call(key_set_url, force:).tap do |set|
        set.select! { |key| key[:use] == PublicKeySet::SIGNATURE }
        set.each(&:verify_key)
      end
    rescue Faraday::Error
      raise
    rescue StandardError => e
      raise UnusableKeySetError,
        I18n.t('clients.demo.delivery_signature_verifier.unusable', url: key_set_url, error: e.message)
    end

    def key_set_url = "#{Settings.oots_france_url}/auth/cles_publiques"
  end
end
