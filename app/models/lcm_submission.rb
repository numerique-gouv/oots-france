# One submission of what France publishes to the Lifecycle Management interface
# of chapter 3.6.3, and its outcome: the instant it was opened, just before the
# gateway is handed it, the message sent, its state and the answer received.
# Nothing else of what France publishes is kept here — the directories are the
# source, read again at each submission.
#
# `unanswered?` is derived from that instant and never written: an answer
# arriving after the deadline still settles it, with nothing to undo.
class LcmSubmission < ApplicationRecord
  PENDING = 'pending'.freeze
  SUCCEEDED = 'succeeded'.freeze
  FAILED = 'failed'.freeze
  UNREADABLE = 'unreadable'.freeze
  NOT_SENT = 'not_sent'.freeze

  STATES = [PENDING, SUCCEEDED, FAILED, UNREADABLE, NOT_SENT].freeze

  # How long a submission waits for its answer before another may leave:
  # chapter 3.6.3 promises no delay.
  RESPONSE_TIMEOUT = 60.minutes

  has_many :responses, class_name: 'LcmResponse', dependent: :restrict_with_exception

  validates :request_id, :sent_at, :header, :message, presence: true
  validates :state, inclusion: { in: STATES }

  scope :pending, -> { where(state: PENDING) }

  def self.latest = order(:sent_at).last

  # A new submission, refused (`nil`) while another still waits for its answer:
  # each one replaces everything France publishes (§3.1), so two crossing ones
  # could no longer be read. The table lock holds a concurrent command back
  # until this one is written.
  def self.open(timeout:, now:, **attributes)
    transaction do
      connection.execute("LOCK TABLE #{quoted_table_name} IN EXCLUSIVE MODE")
      next if pending.exists?(['sent_at > ?', now - timeout])

      create!(**attributes, state: PENDING, sent_at: now)
    end
  end

  STATES.each { |state| define_method(:"#{state}?") { self.state == state } }

  def unanswered?(timeout:, now:) = pending? && sent_at <= now - timeout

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
  # `:unanswered` otherwise. A response naming no request ends the wait; one
  # naming another request is reported only at the deadline, the answer awaited
  # being able to follow it.
  def outcome(timeout:, now:)
    reload
    return state.to_sym unless pending?
    return :unattributed if strays(named: false).exists?
    return unless unanswered?(timeout:, now:)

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
