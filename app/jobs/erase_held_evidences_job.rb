# The term of `HeldEvidence::RETENTION`: nothing arrives to trigger it — a
# requester that never withdraws is exactly that —, hence the sweep. The
# withdrawal refuses evidence past its term on its own, so the sweep decides
# nothing a requester sees; it is what keeps the document from outliving it.
class EraseHeldEvidencesJob < ApplicationJob
  queue_as :default

  def perform
    HeldEvidence.past_retention.includes(:exchange).find_each { |held| erase(held) }
  end

  private

  # One row may not carry away the others, as in `ExpirePreviewSessionsJob`.
  def erase(held)
    EvidenceRequest::EraseHeld.call(held_evidence: held)
  rescue StandardError => e
    Rails.logger.error(
      LogLine.t('jobs.erase_held_evidences_job.failed', id: held.id, error: "#{e.class}: #{e.message}"),
    )
  end
end
