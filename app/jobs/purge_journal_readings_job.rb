# A trace of reading holds an agent's address beside what they read: it is kept
# as long as the journal it traces, and no longer.
class PurgeJournalReadingsJob < ApplicationJob
  queue_as :default

  def perform = JournalReading.past_retention.delete_all
end
