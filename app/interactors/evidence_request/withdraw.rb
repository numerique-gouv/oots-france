module EvidenceRequest
  # Hands over the evidence France holds for a French service provider, as often
  # as it is asked until its term: to the provider's server, under a call token
  # narrowed to no exchange (`by_requester`), and to the user's request card,
  # under the token the portal sealed for that one exchange.
  #
  # `evidence_delivered` once, when the evidence first reaches the requester —
  # pushed, or else first withdrawn by its server. The user opening it from the
  # card is not the requester receiving it, and is not journalled.
  class Withdraw < ApplicationInteractor
    def call
      exchange = context.exchange
      refuse_unheld(exchange) if exchange.evidence_held_until.nil?

      context.evidence = take(exchange)
      fail_with_error(:evidence_erased, errors: [I18n.t('interactors.failures.evidence_erased')]) if context.evidence.nil?
    end

    private

    # Past the term the evidence is no longer handed over, whether or not
    # `EraseHeldEvidencesJob` has destroyed it yet. Under the row lock, so that
    # two withdrawals racing journal the delivery once.
    def take(exchange)
      return if exchange.evidence_held_until.past?

      HeldEvidence.locked(exchange_id: exchange.id) { |held| hand_over(exchange, held) }
    end

    def hand_over(exchange, held)
      evidence = held.readable_part
      return erase_unreadable(exchange, held) if evidence.nil?

      reach_requester(exchange, held, evidence) if context.by_requester && !held.reached_requester?
      evidence
    end

    def reach_requester(exchange, held, evidence)
      held.update!(reached_requester_at: Time.current)
      audit_trail.evidence_delivered(exchange:, evidence:)
    end

    # A document that no longer reads is erased rather than refused for ever,
    # and the caller reads `document_efface`, as past the term.
    def erase_unreadable(exchange, held)
      held.destroy!
      audit_trail.evidence_erased(exchange:, evidence: nil, reason: HeldEvidence::UNREADABLE)
      nil
    end

    def refuse_unheld(exchange)
      key = exchange.evidence_awaited? ? :evidence_not_arrived : :evidence_not_held
      fail_with_error(key, errors: [I18n.t("interactors.failures.#{key}")])
    end
  end
end
