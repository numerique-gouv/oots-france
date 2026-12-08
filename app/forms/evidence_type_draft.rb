# What the administrator typed in the evidence type form, kept while the
# submission it left in waits for its answer: a refusal brings them back to the
# form filled with it.
#
# In the cache rather than the session, whose cookie holds 4 KB once encrypted
# and encoded, where two descriptions of 512 characters reach 2 KB of UTF-8
# with their accents alone; and not in the database, the directories being the
# only copy of what France publishes. Lost, a change form is filled from the
# directories again and an addition form comes back empty, the alert still
# saying what failed.
EvidenceTypeDraft = Data.define(:path, :attributes) do
  def self.keep(submission, path:, attributes:)
    Rails.cache.write(key(submission.id), { path:, attributes: }, expires_in: LcmSubmission::RESPONSE_TIMEOUT + 1.hour)
  end

  def self.find(submission)
    kept = Rails.cache.read(key(submission.id))
    kept && new(**kept)
  end

  def self.key(id) = "evidence_type_draft/#{id}"
end
