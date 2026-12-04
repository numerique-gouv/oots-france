require 'rails_helper'

RSpec.describe PurgeJournalReadingsJob do
  it 'erases the traces older than the retention of the journal, and nothing of the journal' do
    old = create(:journal_reading, created_at: 13.months.ago)
    recent = create(:journal_reading, created_at: 11.months.ago)
    event = create(:audit_event, occurred_at: 13.months.ago)

    described_class.perform_now

    expect(JournalReading.all).to contain_exactly(recent)
    expect(JournalReading.where(id: old.id)).to be_empty
    expect(AuditEvent.where(id: event.id)).to contain_exactly(event)
  end
end
