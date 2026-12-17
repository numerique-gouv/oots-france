# What a screen of the console says of where one LCM submission stands: an
# alert, its type, its title as a key, and the lines under it — what the
# Lifecycle Management interface answered, what the gateway said, or what kept
# the message from leaving.
class LcmSubmissionStatus
  Alert = Data.define(:type, :title, :variables, :details)

  TYPES = {
    preparing: :info, pending: :info, succeeded: :success, unanswered: :warning, unattributed: :warning,
    failed: :error, unreadable: :error, not_sent: :error, unprepared: :error,
  }.freeze

  # What a correspondent sent is cut, so that an answer the Common Services
  # filled with text does not fill the page.
  DETAIL_LIMIT = 400

  attr_reader :submission, :outcome

  # The last submission, read now; `nil` when none was ever sent.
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

  # The deadline the title names, so that the sentence follows it.
  def variables
    return {} unless outcome.in?(%i[unanswered unprepared])

    { delay: I18n.t('presenters.lcm_submission_status.delay', count: LcmSubmission::RESPONSE_TIMEOUT.in_hours.round) }
  end

  def title = failure ? "interactors.failures.#{failure}" : "presenters.lcm_submission_status.#{outcome}#{list}"

  # An outcome left unsettled sends the reader to the list it was saved from,
  # where the directories say what they publish.
  def list
    return unless outcome.in?(%i[unanswered unattributed])

    submission.procedure? ? '.procedures' : '.requirements'
  end

  def response = @response ||= submission.response_for(outcome)

  def details
    case outcome
    when :failed, :unattributed then exceptions
    when :unreadable then received
    # Unanswered, an unconfirmed submission still says what the gateway did.
    when :not_sent, :unanswered then unsent
    else []
    end.map { cut(it) }.compact_blank
  end

  def received = [I18n.t('presenters.lcm_submission_status.received_under', action: response&.action.inspect), response&.content]

  # What kept the message from leaving, before the gateway or at it.
  def unsent = failure ? submission.failure_details : [submission.refusal]

  def exceptions
    Array(response&.exceptions).flat_map do |exception|
      [exception.values_at('code', 'message').compact.join(' : '), exception['detail']]
    end
  end

  def cut(text) = text&.truncate(DETAIL_LIMIT)
end
