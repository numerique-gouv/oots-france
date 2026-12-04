# Who read a subject's data in the journal, and when: an event's page and a
# test's archive, which show or serve decrypted values, and a search by subject
# that queried the journal. Article 28(3)(c) of the implementing regulation asks
# that an unauthorised consultation can be detected; this trace is one means to
# it, which the text does not impose in this form.
#
# Of a search it keeps no criterion — only whether it named a person or an
# organisation, and how many events came back — so as not to become a second
# copy of the subject the journal keeps encrypted.
class JournalReading < ApplicationRecord
  SUBJECT_KINDS = %w[person organisation].freeze

  enum :kind, { event: 'event', test_files: 'test_files', subject_search: 'subject_search' }, validate: true

  # As `Administrator` keeps it, so that one reader is one spelling.
  normalizes :administrator_email, with: ->(email) { email.strip.downcase }

  validates :administrator_email, presence: true

  validates :audit_event_id, presence: true, if: :event?
  validates :audit_event_id, absence: true, unless: :event?
  validates :conversation_id, presence: true, if: :test_files?
  validates :conversation_id, absence: true, unless: :test_files?
  validates :subject_kind, inclusion: { in: SUBJECT_KINDS }, if: :subject_search?
  validates :results_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, if: :subject_search?
  validates :subject_kind, :results_count, absence: true, unless: :subject_search?

  # The same term as the journal's, and like it the deployment's choice.
  scope :past_retention, -> { where(created_at: ...Settings.audit_trail_retention.ago) }

  def readonly? = persisted?
end
