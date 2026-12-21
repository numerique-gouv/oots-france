# One submission of what France publishes to the Lifecycle Management interface
# of chapter 3.6.3, and its outcome: the instant it was opened, the instant the
# gateway was handed its message, the message sent, its state and the answer
# received. Nothing else of what France publishes is kept here — the
# directories are the source, read again at each submission.
#
# Opened from the console, it first prepares: a job reads the directories and
# composes the message, or records under `failure` why none could leave. Its
# `origin` says what the console saved — an evidence type or a procedure —, and
# so which list its outcome sends the administrator to; the command opens one
# without.
#
# `unanswered?` is derived from the opening and never written: an answer
# arriving after the deadline still settles it, with nothing to undo.
class LcmSubmission < ApplicationRecord
  PREPARING = 'preparing'.freeze
  PENDING = 'pending'.freeze
  SUCCEEDED = 'succeeded'.freeze
  FAILED = 'failed'.freeze
  UNREADABLE = 'unreadable'.freeze
  NOT_SENT = 'not_sent'.freeze

  STATES = [PREPARING, PENDING, SUCCEEDED, FAILED, UNREADABLE, NOT_SENT].freeze
  UNSETTLED = [PREPARING, PENDING].freeze

  EVIDENCE_TYPE = 'evidence_type'.freeze
  PROCEDURE = 'procedure'.freeze
  ORIGINS = [EVIDENCE_TYPE, PROCEDURE].freeze

  # How long a submission waits for its answer before another may leave:
  # chapter 3.6.3 promises no delay.
  RESPONSE_TIMEOUT = 60.minutes

  has_many :responses, class_name: 'LcmResponse', dependent: :restrict_with_exception

  validates :opened_at, presence: true
  validates :request_id, :sent_at, :header, :message, presence: true, if: :composed?
  validates :state, inclusion: { in: STATES }
  validates :origin, inclusion: { in: ORIGINS }, allow_nil: true

  scope :pending, -> { where(state: PENDING) }

  def self.latest = order(:opened_at).last

  # A new submission, handed to the gateway at once, refused (`nil`) while
  # another still prepares or waits for its answer: each one replaces
  # everything France publishes (§3.1), so two crossing ones could no longer
  # be read.
  def self.open(timeout:, now:, **attributes)
    exclusively(timeout:, now:) { create!(**attributes, state: PENDING, opened_at: now, sent_at: now) }
  end

  # A new submission whose message a job composes, refused (`nil`) likewise.
  def self.prepare(timeout:, now:, origin:)
    exclusively(timeout:, now:) { create!(state: PREPARING, opened_at: now, origin:) }
  end

  # The table lock holds a concurrent opening back until this one is written.
  def self.exclusively(timeout:, now:)
    transaction do
      connection.execute("LOCK TABLE #{quoted_table_name} IN EXCLUSIVE MODE")
      next if where(state: UNSETTLED).exists?(['opened_at > ?', now - timeout])

      yield
    end
  end
  private_class_method :exclusively

  STATES.each { |state| define_method(:"#{state}?") { self.state == state } }

  # Whether a message was composed: not while preparing, nor when the job
  # could compose none.
  def composed? = !preparing? && failure.nil?

  def unsettled? = state.in?(UNSETTLED)

  def procedure? = origin == PROCEDURE

  def unanswered?(timeout:, now:) = unsettled? && opened_at <= now - timeout

  # The message composed, just before the gateway is handed it — refused
  # (`false`) past the deadline, when another submission may already have
  # opened and two would cross.
  def prepared!(request_id:, header:, message:, sent_at:)
    with_lock do
      next false unless preparing? && !unanswered?(timeout: RESPONSE_TIMEOUT, now: sent_at)

      update!(state: PENDING, request_id:, header:, message:, sent_at:)
    end
  end

  # Why the job could send nothing: a key under `interactors.failures`, and
  # what it names.
  def abandon!(key, details)
    update!(state: NOT_SENT, failure: key.to_s, failure_details: Array(details).map(&:to_s))
  end

  def sent!(message_id) = update!(message_id:)

  def not_sent!(refusal) = update!(state: NOT_SENT, refusal:)

  # The gateway did not confirm the submission, nor refuse it: still pending,
  # with what it said.
  def unconfirmed!(refusal)
    with_lock { update!(refusal:) if pending? }
  end

  def unconfirmed? = pending? && refusal.present?

  def settle!(state) = update!(state:)

  # Where the wait for the answer stands: `nil` while it goes on, the state
  # the worker wrote once it settled the submission, `:unattributed` or
  # `:unanswered` otherwise. A response naming no request ends the wait when
  # the LCM access point sent it, and leaves it running otherwise; one naming
  # another request is reported only at the deadline, the answer awaited being
  # able to follow it.
  #
  # A submission still preparing at its deadline sent nothing: it is
  # `:unprepared`, never unanswered.
  def outcome(timeout:, now:)
    reload
    return state.to_sym unless unsettled?
    return :unattributed if pending? && strays(named: false).exists?
    return unless unanswered?(timeout:, now:)
    return :unprepared if preparing?

    strays.exists? ? :unattributed : :unanswered
  end

  # The response an outcome rests on: the stray one for `:unattributed`, the
  # first that settled the submission otherwise.
  def response_for(outcome)
    outcome == :unattributed ? strays.last : responses.order(:received_at).first
  end

  private

  def strays(named: true) = LcmResponse.unattributed_since(sent_at, named:)
end
