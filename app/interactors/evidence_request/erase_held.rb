module EvidenceRequest
  # Erases evidence France held, once its term has passed, and journals
  # `evidence_erased` where it never reached the requester — neither pushed nor
  # withdrawn by its server: of evidence that did, nothing is lost. A document
  # that no longer reads is erased all the same, the line saying why: the term
  # binds whatever became of the key.
  class EraseHeld < ApplicationInteractor
    def call
      held = context.held_evidence
      exchange = held.exchange

      erased = HeldEvidence.consume(id: held.id) do |taken|
        journal(exchange, taken) unless taken.reached_requester?
        true
      end
      Rails.logger.info(LogLine.t('interactors.evidence_request.erase_held.erased', id: exchange.exchange_id)) if erased
    end

    private

    def journal(exchange, held)
      evidence = held.readable_part
      audit_trail.evidence_erased(exchange:, evidence:, reason: (HeldEvidence::UNREADABLE if evidence.nil?))
    end
  end
end
