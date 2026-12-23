# Article 28(3)(c) of the implementing regulation asks that an unauthorised
# consultation can be detected; this trace is one means to it, which the text
# does not impose in this form.
#
# Of a search it keeps no criterion, so as not to become a second copy of the
# subject the journal keeps encrypted.
class JournalReading < ApplicationRecord
  SUBJECT_KINDS = %w[person organisation].freeze

  enum :kind, { event: 'event', test_files: 'test_files', subject_search: 'subject_search' }, validate: true

  normalizes :administrator_email, with: ->(email) { email.strip.downcase }

  validates :administrator_email, presence: true

  validates :audit_event_id, presence: true, if: :event?
  validates :audit_event_id, absence: true, unless: :event?
  validates :conversation_id, presence: true, if: :test_files?
  validates :conversation_id, absence: true, unless: :test_files?
  validates :subject_kind, inclusion: { in: SUBJECT_KINDS }, if: :subject_search?
  validates :results_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, if: :subject_search?
  validates :subject_kind, :results_count, absence: true, unless: :subject_search?

  scope :past_retention, -> { where(created_at: ...AuditEvent::RETENTION.ago) }

  def readonly? = persisted?
end
