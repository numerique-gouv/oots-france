module DeclarationSubmitting
  # Opens the submission of what the console saved — one evidence type or one
  # procedure, its `origin` — and leaves its reading and sending to a job —
  # refused while another submission prepares or waits for its answer within
  # its deadline.
  class OpenPublication < ApplicationInteractor
    def call
      submission = LcmSubmission.prepare(timeout: LcmSubmission::RESPONSE_TIMEOUT, now: clock.now, origin: context.origin)
      fail_with_error(:lcm_submission_waiting) unless submission

      context.submission = submission
      PublishRevisionJob.perform_later(submission, context.wording, context.target)
    end
  end
end
