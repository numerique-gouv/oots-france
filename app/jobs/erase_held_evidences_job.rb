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
  # Destroyed under its lock, so that a withdrawal holding it either hands it
  # over first or finds it gone.
  def erase(held)
    return unless destroyed?(held)

    Rails.logger.info(LogLine.t('jobs.erase_held_evidences_job.erased', id: held.exchange.exchange_id))
  rescue StandardError => e
    Rails.logger.error(
      LogLine.t('jobs.erase_held_evidences_job.failed', id: held.id, error: "#{e.class}: #{e.message}"),
    )
  end

  def destroyed?(held)
    HeldEvidence.transaction do
      locked = HeldEvidence.lock.find_by(id: held.id)
      next false if locked.nil?

      locked.destroy!
      AuditTrail.new.evidence_erased(exchange: held.exchange, evidence: locked.part)
      true
    end
  end
end
