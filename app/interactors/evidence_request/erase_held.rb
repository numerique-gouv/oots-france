module EvidenceRequest
  # Erases evidence France held for a requester that never withdrew it, once
  # its term has passed, and journals `evidence_erased`. A document that no
  # longer reads is erased all the same, the line saying why: the term binds
  # whatever became of the key.
  class EraseHeld < ApplicationInteractor
    def call
      held = context.held_evidence
      exchange = held.exchange

      erased = HeldEvidence.consume(id: held.id) do |taken|
        evidence = taken.readable_part
        audit_trail.evidence_erased(exchange:, evidence:, reason: (HeldEvidence::UNREADABLE if evidence.nil?))
        true
      end
      Rails.logger.info(LogLine.t('interactors.evidence_request.erase_held.erased', id: exchange.exchange_id)) if erased
    end
  end
end
