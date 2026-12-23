# Chapter 1 §7.9 asks the national link for an authenticity « equivalent to or
# better than that provided by eDelivery Message Exchange », and leaves its form
# to the member state.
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

  def payload(content, exchange)
    {
      'exchange' => exchange.exchange_id,
      'conversation' => exchange.conversation_id,
      'digest' => self.class.digest(content),
      'iat' => clock.now.to_i,
      'reference' => exchange.reference,
    }.compact
  end
end
