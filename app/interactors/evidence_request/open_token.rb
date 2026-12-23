module EvidenceRequest
  # A step and not a lookup in the controller: `EvidenceRequesterNotFound` is a caller at fault
  # here and our own directory drifting on the incoming path, and the step says which.
  class OpenToken < ApplicationInteractor
    def call
      keep(token_opener.open(context.token))
    rescue EvidenceRequesterNotFound => e
      fail_with_error(:unknown_requester, errors: [e.message])
    rescue InvalidTokenError => e
      fail_with_error(:invalid_token, errors: [e.message])
    rescue Faraday::Error, UnusableKeySetError => e
      fail_with_error(:requester_keys_unreachable, errors: [e.message])
    end

    private

    def keep(opened)
      kept = context
      kept.requester = opened.requester
      kept.beneficiary = opened.beneficiary
      kept.token_id = opened.jti
      kept.token_expiry = opened.expires_at
      kept.reference = opened.reference
      kept.fake_france_connect = opened.fake_france_connect
    end

    def token_opener = context.token_opener ||= BeneficiaryToken.new(clock:)
  end
end
