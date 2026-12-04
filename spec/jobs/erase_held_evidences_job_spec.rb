require 'rails_helper'

# RG6 of OOTS-357, and the line the user asked the journal to keep of evidence
# erased without having been withdrawn.
RSpec.describe EraseHeldEvidencesJob do
  include ActiveSupport::Testing::TimeHelpers

  let(:part) { MimePart.new(mime_type: 'application/pdf', content_id: 'cid:piece@oots', content: '%PDF') }
  let!(:exchange) { create(:exchange, :sent).hold_evidence!(part) }

  # CA6.
  it 'erases evidence held past the term, and leaves the exchange delivered' do
    travel(24.hours + 1.minute) { described_class.perform_now }

    expect(HeldEvidence.count).to eq(0)
    expect(exchange.reload).to have_attributes(status: 'delivered', evidence_held_until: be_present)
  end

  it 'journals the erasure with the fingerprint of the evidence lost' do
    travel(24.hours + 1.minute) { described_class.perform_now }

    expect(AuditEvent.sole).to have_attributes(
      event_type: 'evidence_erased', exchange_id: exchange.exchange_id,
      evidence_digest: Digest::SHA256.hexdigest('%PDF'), evidence_mime_type: 'application/pdf',
    )
  end

  it 'says the exchange to the application log' do
    allow(Rails.logger).to receive(:info)

    travel(24.hours + 1.minute) { described_class.perform_now }

    expect(Rails.logger).to have_received(:info).with(include(exchange.exchange_id))
  end

  it 'leaves evidence still within the term' do
    travel(23.hours) { described_class.perform_now }

    expect(HeldEvidence.count).to eq(1)
    expect(AuditEvent.count).to eq(0)
  end

  # One row may not carry away the others, as in `ExpirePreviewSessionsJob`.
  it 'erases the evidence behind one that fails' do
    other = create(:exchange, :sent).hold_evidence!(part)
    trail = AuditTrail.new
    allow(AuditTrail).to receive(:new).and_return(trail)
    allow(trail).to receive(:evidence_erased).and_call_original
    allow(trail).to receive(:evidence_erased).with(hash_including(exchange:)).and_raise(ArgumentError)

    travel(24.hours + 1.minute) { described_class.perform_now }

    expect(HeldEvidence.pluck(:exchange_id)).to eq([exchange.id])
    expect(other.reload.held_evidence).to be_nil
  end
end
