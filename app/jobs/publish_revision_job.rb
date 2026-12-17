# Reads what the directories publish for France, applies the one evidence type
# or the one procedure the console saved — the submission's `origin` says which
# — and submits the whole, so that saving answers without waiting on the
# directories or the gateway (chapter 3.6.3 §3.1: a submission replaces
# everything a member state publishes).
#
# What keeps the message from leaving becomes the outcome of the submission,
# an unforeseen error included. Nothing is retried.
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
  # saying what stopped the job, as it does of a gateway that did not confirm.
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
