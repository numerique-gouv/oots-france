module DeclarationSubmitting
  class OpenPublication < ApplicationInteractor
    def call
      submission = LcmSubmission.prepare(timeout: LcmSubmission::RESPONSE_TIMEOUT, now: clock.now, origin: context.origin)
      fail_with_error(:lcm_submission_waiting) unless submission

      context.submission = submission
      PublishRevisionJob.perform_later(submission, context.wording, context.target)
    end
  end
end
