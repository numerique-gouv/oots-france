# The term of `HeldEvidence::RETENTION`, which every evidence held reaches,
# pushed, withdrawn or neither: nothing arrives to trigger it, hence the sweep. The
# withdrawal refuses evidence past its term on its own, so the sweep decides
# nothing a requester sees; it is what keeps the document from outliving it.
class EraseHeldEvidencesJob < ApplicationJob
  include RowSweep

  queue_as :default

  def perform
    HeldEvidence.past_retention.includes(:exchange).find_each { |held| erase(held) }
    fail_if_rows_failed
  end

  private

  # One row may not carry away the others, as in `ExpirePreviewSessionsJob`.
  def erase(held)
    EvidenceRequest::EraseHeld.call(held_evidence: held)
  rescue StandardError => e
    row_failed(LogLine.t('jobs.erase_held_evidences_job.failed', id: held.id, error: "#{e.class}: #{e.message}"))
  end
end
