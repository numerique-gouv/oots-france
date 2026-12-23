class LcmSubmissionStatus
  Alert = Data.define(:type, :title, :variables, :details)

  TYPES = {
    preparing: :info, pending: :info, succeeded: :success, unanswered: :warning, unattributed: :warning,
    failed: :error, unreadable: :error, not_sent: :error, unprepared: :error,
  }.freeze

  DETAIL_LIMIT = 400

  attr_reader :submission, :outcome

  def self.latest(now: Clock.new.now)
    submission = LcmSubmission.latest
    submission && new(submission, now:)
  end

  def initialize(submission, now: Clock.new.now)
    @submission = submission
    @outcome = submission.outcome(timeout: LcmSubmission::RESPONSE_TIMEOUT, now:) || submission.state.to_sym
  end

  def waiting? = outcome.in?(%i[preparing pending])

  def preparing? = outcome == :preparing

  def succeeded? = outcome == :succeeded

  # Whether the administrator goes back to the form, the failure being the
  # submission's own.
  def refused? = outcome.in?(%i[failed unreadable not_sent unprepared])

  def alert = Alert.new(type: TYPES.fetch(outcome), title:, variables:, details:)

  private

  def failure = submission.failure

  def variables
    return {} unless outcome.in?(%i[unanswered unprepared])

    { delay: I18n.t('presenters.lcm_submission_status.delay', count: LcmSubmission::RESPONSE_TIMEOUT.in_hours.round) }
  end

  def title = failure ? "interactors.failures.#{failure}" : "presenters.lcm_submission_status.#{outcome}#{list}"

  def list
    return unless outcome.in?(%i[unanswered unattributed])

    submission.procedure? ? '.procedures' : '.requirements'
  end

  def response = @response ||= submission.response_for(outcome)

  def details
    case outcome
    when :failed, :unattributed then exceptions
    when :unreadable then received
    when :not_sent, :unanswered then unsent
    else []
    end.map { cut(it) }.compact_blank
  end

  def received = [I18n.t('presenters.lcm_submission_status.received_under', action: response&.action.inspect), response&.content]

  def unsent = failure ? submission.failure_details : [submission.refusal]

  def exceptions
    Array(response&.exceptions).flat_map do |exception|
      [exception.values_at('code', 'message').compact.join(' : '), exception['detail']]
    end
  end

  def cut(text) = text&.truncate(DETAIL_LIMIT)
end
