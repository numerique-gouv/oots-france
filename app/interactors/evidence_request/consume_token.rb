module EvidenceRequest
  # Spends the token just opened: a `jti` its issuer already presented is
  # refused, whatever the first call became — a request refused further on has
  # still spent it.
  class ConsumeToken < ApplicationInteractor
    def call
      return if PresentedToken.consume(requester_id: context.requester.id, jti: context.token_id,
        expires_at: context.token_expiry, now: clock.now)

      fail_with_error(:invalid_token, errors: [I18n.t('interactors.evidence_request.consume_token.replayed')])
    end
  end
end
