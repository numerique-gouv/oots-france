class EraseHeldEvidencesJob < ApplicationJob
  include RowSweep

  queue_as :default

  def perform
    HeldEvidence.past_retention.includes(:exchange).find_each { |held| erase(held) }
    fail_if_rows_failed
  end

  private

  # One row may not carry away the others, as in `ExpireExchangesJob`.
  def erase(held)
    EvidenceRequest::EraseHeld.call(held_evidence: held)
  rescue StandardError => e
    row_failed(LogLine.t('jobs.erase_held_evidences_job.failed', id: held.id, error: "#{e.class}: #{e.message}"))
  end
end
