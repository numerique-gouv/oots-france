module DeclarationSubmitting
  # Waits for the outcome the worker writes as the answer arrives, until
  # `LcmSubmission::RESPONSE_TIMEOUT`: chapter 3.6.3 promises no delay.
  class Await < ApplicationInteractor
    PAUSE = 5.seconds

    def call
      pause.call(PAUSE) until (context.outcome = submission.outcome(timeout: LcmSubmission::RESPONSE_TIMEOUT, now: clock.now))
      context.response = submission.response_for(context.outcome)
    end

    private

    def submission = context.submission

    def pause = context.pause ||= method(:sleep)
  end
end
