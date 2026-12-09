module EvidenceRequest
  # Opens the token a French service provider sent: whose it is, and whom the
  # evidence is about.
  #
  # A step, and not a lookup in the controller, because `EvidenceRequesterNotFound`
  # means two different things depending on where it is raised — a caller at
  # fault here, our own directory drifting on the incoming path — and the step
  # that knows which is which is the one that should say so.
  class OpenToken < ApplicationInteractor
    def call
      keep(token_opener.open(context.token))
    rescue EvidenceRequesterNotFound => e
      fail_with_error(:unknown_requester, errors: [e.message])
    rescue InvalidTokenError => e
      fail_with_error(:invalid_token, errors: [e.message])
    # The requester's own server, and not its token: upstream of this call.
    rescue Faraday::Error, UnusableKeySetError => e
      fail_with_error(:requester_keys_unreachable, errors: [e.message])
    end

    private

    def keep(opened)
      context.requester = opened.requester
      context.beneficiary = opened.beneficiary
      context.token_id = opened.jti
      context.token_expiry = opened.expires_at
      context.reference = opened.reference
    end

    def token_opener = context.token_opener ||= BeneficiaryToken.new(clock:)
  end
end
