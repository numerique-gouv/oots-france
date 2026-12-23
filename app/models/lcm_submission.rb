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

  # Chapter 3.6.3 promises no delay for the answer.
  RESPONSE_TIMEOUT = 60.minutes

  has_many :responses, class_name: 'LcmResponse', dependent: :restrict_with_exception

  validates :opened_at, presence: true
  validates :request_id, :sent_at, :header, :message, presence: true, if: :composed?
  validates :state, inclusion: { in: STATES }
  validates :origin, inclusion: { in: ORIGINS }, allow_nil: true

  scope :pending, -> { where(state: PENDING) }

  def self.latest = order(:opened_at).last

  # Refused (`nil`) while another still prepares or waits for its answer: each
  # one replaces everything France publishes (chapter 3.6.3 §3.1), so two
  # crossing ones could no longer be read.
  def self.open(timeout:, now:, **attributes)
    exclusively(timeout:, now:) { create!(**attributes, state: PENDING, opened_at: now, sent_at: now) }
  end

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

  def composed? = !preparing? && failure.nil?

  def unsettled? = state.in?(UNSETTLED)

  def procedure? = origin == PROCEDURE

  def unanswered?(timeout:, now:) = unsettled? && opened_at <= now - timeout

  # Refused (`false`) past the deadline, when another submission may already
  # have opened and two would cross.
  def prepared!(request_id:, header:, message:, sent_at:)
    with_lock do
      next false unless preparing? && !unanswered?(timeout: RESPONSE_TIMEOUT, now: sent_at)

      update!(state: PENDING, request_id:, header:, message:, sent_at:)
    end
  end

  def abandon!(key, details)
    update!(state: NOT_SENT, failure: key.to_s, failure_details: Array(details).map(&:to_s))
  end

  def sent!(message_id) = update!(message_id:)

  def not_sent!(refusal) = update!(state: NOT_SENT, refusal:)

  def unconfirmed!(refusal)
    with_lock { update!(refusal:) if pending? }
  end

  def unconfirmed? = pending? && refusal.present?

  def settle!(state) = update!(state:)

  # A response naming no request ends the wait when the LCM access point sent
  # it, and leaves it running otherwise; one naming another request is reported
  # only at the deadline, the answer awaited being able to follow it.
  def outcome(timeout:, now:)
    reload
    return state.to_sym unless unsettled?
    return :unattributed if pending? && strays(named: false).exists?
    return unless unanswered?(timeout:, now:)
    return :unprepared if preparing?

    strays.exists? ? :unattributed : :unanswered
  end

  def response_for(outcome)
    outcome == :unattributed ? strays.last : responses.order(:received_at).first
  end

  private

  def strays(named: true) = LcmResponse.unattributed_since(sent_at, named:)
end
