# What a screen of the console says of where one LCM submission stands: an
# alert, its type, its title as a key, and the lines under it — what the
# Lifecycle Management interface answered, or what the gateway said.
class LcmSubmissionStatus
  Alert = Data.define(:type, :title, :details)

  TYPES = {
    pending: :info, succeeded: :success, unanswered: :warning, unattributed: :warning,
    failed: :error, unreadable: :error, not_sent: :error,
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
    @outcome = submission.outcome(timeout: LcmSubmission::RESPONSE_TIMEOUT, now:) || :pending
  end

  def waiting? = outcome == :pending

  def succeeded? = outcome == :succeeded

  # Whether the administrator goes back to the form, the failure being the
  # submission's own.
  def refused? = outcome.in?(%i[failed unreadable not_sent])

  def alert = Alert.new(type: TYPES.fetch(outcome), title: "presenters.lcm_submission_status.#{outcome}", details:)

  private

  def response = @response ||= submission.response_for(outcome)

  def details
    case outcome
    when :failed, :unattributed then exceptions
    when :unreadable then [I18n.t('presenters.lcm_submission_status.received_under', action: cut(response&.action.inspect)), cut(response&.content)]
    # Unanswered, an unconfirmed submission still says what the gateway did.
    when :not_sent, :unanswered then [cut(submission.refusal)]
    else []
    end.compact_blank
  end

  def exceptions
    Array(response&.exceptions).flat_map do |exception|
      [cut(exception.values_at('code', 'message').compact.join(' : ')), cut(exception['detail'])]
    end
  end

  def cut(text) = text&.truncate(DETAIL_LIMIT)
end
