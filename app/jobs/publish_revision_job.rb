# Reads what the directories publish for France and submits the whole, the one
# revision applied: chapter 3.6.3 §3.1, a submission replaces everything a
# member state publishes.
class PublishRevisionJob < ApplicationJob
  queue_as :default

  def perform(submission, wording, target)
    return unless submission.preparing?

    outcome = publication(submission).call(submission:, wording:, **target)
    abandon(submission, outcome.error[:key], outcome.error[:errors]) if outcome.failure?
  rescue StandardError => e
    interrupted(submission, "#{e.class}: #{e.message}")
    raise
  end

  private

  def publication(submission)
    submission.procedure? ? DeclarationSubmitting::PublishProcedure : DeclarationSubmitting::PublishEvidenceType
  end

  # Once composed, the message may have left: the submission stays pending,
  # saying what stopped the job.
  def interrupted(submission, error)
    abandon(submission, :lcm_submission_interrupted, [error])
    submission.unconfirmed!(error)
  end

  # Left alone once `Submit` moved it past preparing, having recorded its own
  # outcome.
  def abandon(submission, key, details)
    submission.with_lock { submission.abandon!(key, details) if submission.preparing? }
  end
end
