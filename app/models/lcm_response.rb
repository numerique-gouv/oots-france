class LcmResponse < ApplicationRecord
  belongs_to :submission, class_name: 'LcmSubmission', foreign_key: :lcm_submission_id, optional: true, inverse_of: :responses

  validates :received_at, presence: true

  # A `text` column refuses bytes that are not UTF-8, and NUL: kept anyway,
  # the message being erased from the gateway once retrieved.
  normalizes :content, with: ->(content) { content.scrub.delete("\u0000") }

  scope :unattributed, -> { where(lcm_submission_id: nil) }

  # One naming no request counts only when the LCM access point sent it
  # (chapter 3.6.3 §3.6): from another party it is not an answer of the Common
  # Services.
  def self.unattributed_since(instant, named: true)
    found = unattributed.where(received_at: instant..).order(:received_at)
    anonymous = found.where(request_id: nil, from_lcm_party: true)
    named ? found.where.not(request_id: nil).or(anonymous) : anonymous
  end
end
