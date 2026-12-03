# The `Oots-Signature` header the delivery of an evidence carries: a compact JWS
# whose payload names the exchange and the conversation it answers, the digest
# of the body, the instant it was signed and the service provider's reference
# when there is one, signed with the key `/auth/cles_publiques` publishes under
# `use: sig`. Chapter 1 §7.9 asks the national link for an authenticity
# « equivalent to or better than that provided by eDelivery Message Exchange »,
# and leaves its form to the member state.
#
# The payload is attached, not detached: a service provider reads what was
# signed without rebuilding it, and checks the body against the digest.
class DeliverySignature
  HEADER = 'Oots-Signature'.freeze
  ALGORITHM = BeneficiaryToken::SIGNATURE.sole

  def initialize(clock: Clock.new)
    @clock = clock
  end

  def call(content, exchange)
    jwk = Settings.delivery_signing_key_jwk

    JWT.encode(payload(content, exchange), JWT::JWK.new(jwk).signing_key, ALGORITHM,
      kid: PublicKeySet.new(jwk, use: PublicKeySet::SIGNATURE).kid)
  end

  def self.digest(content) = OpenSSL::Digest::SHA256.hexdigest(content)

  private

  attr_reader :clock

  # `reference` only where the token that opened the exchange gave one.
  def payload(content, exchange)
    {
      'echange' => exchange.exchange_id,
      'conversation' => exchange.conversation_id,
      'empreinte' => self.class.digest(content),
      'iat' => clock.now.to_i,
      'reference' => exchange.reference,
    }.compact
  end
end
