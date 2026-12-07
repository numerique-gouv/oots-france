module EvidenceRequest
  # Hands a French service provider, once, the evidence France holds for it.
  # The row is locked, destroyed and journalled in one transaction, and the
  # bytes leave only once it has committed: of two withdrawals racing, the
  # second finds nothing, and evidence lost on the connection afterwards is lost
  # — « erased at the first withdrawal » is the decision taken.
  #
  # `evidence_delivered`, as for the evidence pushed: the line says that the
  # evidence reached the requester, whichever of the two ways it took.
  class Withdraw < ApplicationInteractor
    def call
      exchange = context.exchange
      refuse_unheld(exchange) if exchange.evidence_held_until.nil?

      context.evidence = take(exchange)
      fail_with_error(:evidence_erased, errors: [I18n.t('interactors.failures.evidence_erased')]) if context.evidence.nil?
    end

    private

    # Past the term the evidence is no longer handed over, whether or not
    # `EraseHeldEvidencesJob` has destroyed it yet.
    def take(exchange)
      return if exchange.evidence_held_until.past?

      HeldEvidence.consume(exchange_id: exchange.id) { |held| journal(exchange, held.readable_part) }
    end

    # A document that no longer reads is erased rather than refused for ever,
    # and the requester reads `document_efface`, as past the term.
    def journal(exchange, evidence)
      if evidence
        audit_trail.evidence_delivered(exchange:, evidence:)
      else
        audit_trail.evidence_erased(exchange:, evidence:, reason: HeldEvidence::UNREADABLE)
      end
      evidence
    end

    def refuse_unheld(exchange)
      key = exchange.evidence_awaited? ? :evidence_not_arrived : :evidence_not_held
      fail_with_error(key, errors: [I18n.t("interactors.failures.#{key}")])
    end
  end
end
