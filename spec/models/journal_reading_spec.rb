require 'rails_helper'

RSpec.describe JournalReading do
  include ActiveSupport::Testing::TimeHelpers

  it 'names the event an event reading read' do
    expect(build(:journal_reading, kind: 'event', audit_event_id: nil)).not_to be_valid
  end

  it 'names the conversation a test files reading read, and no event' do
    expect(build(:journal_reading, kind: 'test_files', audit_event_id: nil, conversation_id: 'c')).to be_valid
    expect(build(:journal_reading, kind: 'test_files', audit_event_id: nil)).not_to be_valid
    expect(build(:journal_reading, kind: 'test_files', conversation_id: 'c')).not_to be_valid
  end

  it 'says of a search only what it named and how many events came back' do
    search = { kind: 'subject_search', audit_event_id: nil }

    expect(build(:journal_reading, **search, subject_kind: 'person', results_count: 0)).to be_valid
    expect(build(:journal_reading, **search, subject_kind: 'somebody', results_count: 0)).not_to be_valid
    expect(build(:journal_reading, **search, subject_kind: 'person')).not_to be_valid
    expect(build(:journal_reading, subject_kind: 'person', results_count: 0)).not_to be_valid
  end

  it 'keeps the address as an administrator is kept' do
    expect(create(:journal_reading, administrator_email: ' Agent@Example.gouv.fr ').administrator_email)
      .to eq('agent@example.gouv.fr')
  end

  it 'refuses a kind of reading nobody traces' do
    expect(build(:journal_reading, kind: 'listing')).not_to be_valid
  end

  it 'cannot be changed once written' do
    expect { create(:journal_reading).update!(audit_event_id: 2) }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end

  it 'is past retention beyond the term of the journal, and not on it' do
    freeze_time do
      old = create(:journal_reading, created_at: Settings.audit_trail_retention.ago - 1.second)
      create(:journal_reading, created_at: Settings.audit_trail_retention.ago)

      expect(described_class.past_retention).to contain_exactly(old)
    end
  end
end
