module Card
  # What tells the contract a call to its resolution is the request card's
  # own, which its rate limit does not count: the card's server asks for every
  # user of every portal from one address, and counts each user itself
  # (`Card::BaseController#throttle_resolutions`). A value only this
  # deployment can sign, valid for `VALIDITY` (OOTS-351, decision of 2026-12-08).
  module ResolutionVoucher
    HEADER = 'Oots-Carte'.freeze
    PURPOSE = :card_resolution
    VALIDITY = 1.minute

    def self.issue = verifier.generate(PURPOSE.to_s, expires_in: VALIDITY)

    def self.valid?(value) = verifier.verified(value.to_s) == PURPOSE.to_s

    def self.verifier = Rails.application.message_verifier(PURPOSE)
    private_class_method :verifier
  end
end
