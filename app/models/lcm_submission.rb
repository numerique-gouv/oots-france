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

  has_many :responses, class_name: 'LcmResponse', dependent: :restrict_with_exception

  validates :request_id, :sent_at, :header, :message, presence: true
  validates :state, inclusion: { in: STATES }

  scope :pending, -> { where(state: PENDING) }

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
end
