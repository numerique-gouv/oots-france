require 'rails_helper'

RSpec.describe EvidenceRequest::Withdraw do
  include ActiveSupport::Testing::TimeHelpers

  subject(:withdraw) { described_class.call(exchange:) }

  let(:part) { MimePart.new(mime_type: 'application/pdf', content_id: 'cid:piece@oots', content: '%PDF') }
  let(:exchange) { create(:exchange, :sent) }

  it 'hands the evidence over once' do
    exchange.hold_evidence!(part)

    expect(withdraw.evidence).to eq(part)
    expect(described_class.call(exchange: exchange.reload).error[:key]).to eq(:evidence_erased)
  end

  # Erased and journalled together: a journal that cannot be written leaves the
  # evidence to withdraw again, rather than lost without a trace.
  it 'keeps the evidence when the journal cannot be written' do
    exchange.hold_evidence!(part)
    trail = instance_double(AuditTrail)
    allow(trail).to receive(:evidence_delivered).and_raise(ActiveRecord::StatementInvalid)

    expect { described_class.call(exchange:, audit_trail: trail) }.to raise_error(ActiveRecord::StatementInvalid)
    expect(HeldEvidence.count).to eq(1)
  end

  it 'refuses evidence past the term' do
    exchange.hold_evidence!(part)

    travel_to(24.hours.from_now + 1.second) { expect(withdraw.error[:key]).to eq(:evidence_erased) }
    expect(HeldEvidence.count).to eq(1)
  end

  it 'tells evidence not yet arrived from evidence never held' do
    expect(withdraw.error[:key]).to eq(:evidence_not_arrived)

    exchange.delivered!
    expect(described_class.call(exchange:).error[:key]).to eq(:evidence_not_held)
  end
end
