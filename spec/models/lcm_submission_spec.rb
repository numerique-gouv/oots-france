require 'rails_helper'

# The outcomes themselves are read through `DeclarationSubmitting::Await`, which
# asks this one until it answers; the waiting page asks it once per display.
RSpec.describe LcmSubmission do
  describe '#outcome' do
    let(:submission) { create(:lcm_submission, sent_at: Time.zone.parse('2026-12-02T10:00:00Z')) }

    it 'says nothing yet while the submission waits within its deadline' do
      expect(submission.outcome(timeout: 60.minutes, now: submission.sent_at + 1.minute)).to be_nil
    end

    it 'reads the state the worker wrote since' do
      described_class.find(submission.id).settle!(described_class::SUCCEEDED)

      expect(submission.outcome(timeout: 60.minutes, now: submission.sent_at + 1.minute)).to eq(:succeeded)
    end
  end

  describe '#outcome on a response naming no request' do
    let(:submission) { create(:lcm_submission, sent_at: Time.zone.parse('2026-12-02T10:00:00Z')) }

    def answer(from_lcm_party:)
      LcmResponse.create!(received_at: submission.sent_at + 1.minute, status: LcmResponseParser::FAILURE, from_lcm_party:)
    end

    it 'ends the wait when the LCM access point sent it' do
      answer(from_lcm_party: true)

      expect(submission.outcome(timeout: 60.minutes, now: submission.sent_at + 2.minutes)).to eq(:unattributed)
    end

    it 'leaves the wait running when another access point sent it, then finds the submission unanswered' do
      answer(from_lcm_party: false)

      expect(submission.outcome(timeout: 60.minutes, now: submission.sent_at + 2.minutes)).to be_nil
      expect(submission.outcome(timeout: 60.minutes, now: submission.sent_at + 61.minutes)).to eq(:unanswered)
    end
  end

  describe '.prepare' do
    let(:now) { Time.zone.parse('2026-12-08T10:00:00Z') }

    it 'opens a submission preparing, with no message yet' do
      expect(described_class.prepare(timeout: 60.minutes, now:, origin: 'procedure'))
        .to have_attributes(state: 'preparing', opened_at: now, sent_at: nil, message: nil, origin: 'procedure')
    end

    it 'refuses an origin the console does not save' do
      expect { described_class.prepare(timeout: 60.minutes, now:, origin: 'requirement') }.to raise_error(ActiveRecord::RecordInvalid)
    end

    it 'refuses while another prepares within its deadline, and so does the command' do
      create(:lcm_submission, :preparing, opened_at: now - 59.minutes)

      expect(described_class.prepare(timeout: 60.minutes, now:, origin: 'procedure')).to be_nil
      expect(described_class.open(timeout: 60.minutes, now:, request_id: 'urn:uuid:x', header: 'h', message: 'm')).to be_nil
    end

    it 'opens one once the other is past its deadline' do
      create(:lcm_submission, :preparing, opened_at: now - 61.minutes)

      expect(described_class.prepare(timeout: 60.minutes, now:, origin: 'procedure')).to be_preparing
    end
  end

  # RG9 of OOTS-397: the deadline runs from the saving, not from the sending.
  describe 'a submission sent long after it was opened' do
    let(:now) { Time.zone.parse('2026-12-08T10:00:00Z') }

    it 'is unanswered, and lets another open, once its opening is past the deadline' do
      submission = create(:lcm_submission, opened_at: now - 61.minutes, sent_at: now - 1.minute)

      expect(submission.outcome(timeout: 60.minutes, now:)).to eq(:unanswered)
      expect(described_class.prepare(timeout: 60.minutes, now:, origin: 'procedure')).to be_preparing
    end

    it 'holds another back while its opening is within the deadline' do
      create(:lcm_submission, opened_at: now - 59.minutes, sent_at: now - 1.minute)

      expect(described_class.prepare(timeout: 60.minutes, now:, origin: 'procedure')).to be_nil
    end
  end

  describe 'a submission preparing' do
    let(:opened_at) { Time.zone.parse('2026-12-08T10:00:00Z') }
    let(:submission) { create(:lcm_submission, :preparing, opened_at:) }

    it 'has no outcome until its deadline, a stray answer notwithstanding, then was never prepared' do
      LcmResponse.create!(received_at: opened_at + 1.minute, status: LcmResponseParser::FAILURE, from_lcm_party: true)

      expect(submission.outcome(timeout: 60.minutes, now: opened_at + 59.minutes)).to be_nil
      expect(submission.outcome(timeout: 60.minutes, now: opened_at + 61.minutes)).to eq(:unprepared)
    end

    it 'waits for its answer once its message is composed' do
      expect(submission.prepared!(request_id: 'urn:uuid:x', header: 'h', message: 'm', sent_at: opened_at + 1.minute)).to be(true)

      expect(submission).to have_attributes(state: 'pending', sent_at: opened_at + 1.minute)
    end

    # Another may have opened since: two submissions would cross (§3.1).
    it 'refuses its message past its deadline' do
      expect(submission.prepared!(request_id: 'urn:uuid:x', header: 'h', message: 'm', sent_at: opened_at + 61.minutes)).to be(false)

      expect(submission.reload).to be_preparing
    end

    it 'keeps why nothing could leave' do
      submission.abandon!(:common_services_refused, ['Evidence Broker : injoignable'])

      expect(submission.reload).to have_attributes(state: 'not_sent', failure: 'common_services_refused',
        failure_details: ['Evidence Broker : injoignable'])
    end
  end
end
