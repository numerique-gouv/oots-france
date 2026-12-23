# In the cache rather than the session, whose cookie holds 4 KB once encrypted and encoded, where
# two descriptions of 512 characters reach 2 KB of UTF-8 with their accents alone; and not in the
# database, the directories being the only copy of what France publishes.
PublicationDraft = Data.define(:path, :attributes) do
  def self.keep(submission, path:, attributes:)
    Rails.cache.write(key(submission.id), { path:, attributes: }, expires_in: LcmSubmission::RESPONSE_TIMEOUT + 1.hour)
  end

  def self.find(submission)
    kept = Rails.cache.read(key(submission.id))
    kept && new(**kept)
  end

  def self.key(id) = "publication_draft/#{id}"
end
