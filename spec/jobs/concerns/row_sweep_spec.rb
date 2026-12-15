require 'rails_helper'

# CA8 of OOTS-425, through GoodJob itself rather than the test adapter: the run
# is recorded as failed, and nothing is enqueued to replay it — the next
# minute's run takes the row again.
RSpec.describe RowSweep do
  include ActiveSupport::Testing::TimeHelpers

  let(:part) { MimePart.new(mime_type: 'application/pdf', content_id: 'cid:piece@oots', content: '%PDF') }

  before do
    create(:exchange, :sent).tap { it.hold_evidence!(part) }
    allow(EvidenceRequest::EraseHeld).to receive(:call).and_raise(ArgumentError)
    allow(Rails.logger).to receive(:error)
  end

  it 'leaves GoodJob one finished run, failed, and no retry' do
    adapter = GoodJob::Adapter.new(execution_mode: :inline)

    travel(24.hours + 1.minute) do
      adapter.enqueue(EraseHeldEvidencesJob.new)
    rescue RowSweep::RowsFailed
      nil
    end

    expect(GoodJob::Job.sole).to have_attributes(
      job_class: 'EraseHeldEvidencesJob', finished_at: be_present, error: start_with('RowSweep::RowsFailed'),
    )
  ensure
    adapter&.shutdown
  end
end
