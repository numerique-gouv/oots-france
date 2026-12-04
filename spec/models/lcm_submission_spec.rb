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
end
