# What came back under the service `LifecycleManager`, kept whole: the body as
# received — or the envelope when the body cannot be found —, what could be
# read of it, and the submission it is attributed to, if any: one that cannot be
# attributed is kept all the same, unattached.
class LcmResponse < ApplicationRecord
  belongs_to :submission, class_name: 'LcmSubmission', foreign_key: :lcm_submission_id, optional: true, inverse_of: :responses

  validates :received_at, presence: true

  # A `text` column refuses bytes that are not UTF-8, and NUL: kept anyway,
  # the message being erased from the gateway once retrieved.
  normalizes :content, with: ->(content) { content.scrub.delete("\u0000") }

  scope :unattributed, -> { where(lcm_submission_id: nil) }

  # Those received since `instant` that settled nothing; `named: false` keeps
  # those naming no request alone. One naming no request counts only when the
  # LCM access point sent it (chapter 3.6.3 §3.6): from another party it is not
  # an answer of the Common Services.
  def self.unattributed_since(instant, named: true)
    found = unattributed.where(received_at: instant..).order(:received_at)
    anonymous = found.where(request_id: nil, from_lcm_party: true)
    named ? found.where.not(request_id: nil).or(anonymous) : anonymous
  end
end
