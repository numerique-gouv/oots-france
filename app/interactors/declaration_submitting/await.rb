module DeclarationSubmitting
  # Waits for the outcome the worker writes as the answer arrives, until the
  # deadline the deployment sets: chapter 3.6.3 promises no delay.
  class Await < ApplicationInteractor
    PAUSE = 5.seconds

    def call
      pause.call(PAUSE) until (context.outcome = outcome)
      context.response = context.outcome == :unattributed ? strays.last : submission.responses.order(:received_at).first
    end

    private

    def submission = context.submission

    def pause = context.pause ||= method(:sleep)

    def outcome
      submission.reload
      return submission.state.to_sym unless submission.pending?
      return :unattributed if strays(named: false).exists?
      return unless submission.unanswered?(timeout: Settings.lcm_response_timeout, now: clock.now)

      strays.exists? ? :unattributed : :unanswered
    end

    # One naming no request ends the wait; one naming another request is
    # reported only at the deadline, the answer awaited being able to follow it.
    def strays(named: true) = LcmResponse.unattributed_since(submission.sent_at, named:)
  end
end
