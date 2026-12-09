require 'rails_helper'

RSpec.describe EvidenceRequest::Withdraw do
  include ActiveSupport::Testing::TimeHelpers

  subject(:withdraw) { described_class.call(exchange:, by_requester: true) }

  let(:part) { MimePart.new(mime_type: 'application/pdf', content_id: 'cid:piece@oots', content: '%PDF') }
  let(:exchange) { create(:exchange, :sent) }

  # CA8, CA11 of OOTS-394.
  it 'hands the evidence over at every withdrawal, journalling the first alone' do
    exchange.hold_evidence!(part)

    expect(withdraw.evidence).to eq(part)
    expect(described_class.call(exchange: exchange.reload, by_requester: true).evidence).to eq(part)
    expect(HeldEvidence.sole.reached_requester_at).to be_present
    expect(AuditEvent.where(event_type: 'evidence_delivered').count).to eq(1)
  end

  # CA11: the user opening it is not the requester receiving it.
  it 'journals nothing when the card opens it, and the first withdrawal after' do
    exchange.hold_evidence!(part)

    expect(described_class.call(exchange:, by_requester: false).evidence).to eq(part)
    expect(AuditEvent.count).to eq(0)
    expect(HeldEvidence.sole.reached_requester_at).to be_nil

    withdraw
    expect(AuditEvent.sole.event_type).to eq('evidence_delivered')
  end

  it 'journals nothing for evidence already pushed' do
    exchange.hold_evidence!(part, pushed: true)

    expect(withdraw.evidence).to eq(part)
    expect(AuditEvent.count).to eq(0)
  end

  # Marked and journalled together: a journal that cannot be written leaves the
  # evidence to journal at the next withdrawal, rather than reached without a trace.
  it 'leaves the evidence unreached when the journal cannot be written' do
    exchange.hold_evidence!(part)
    trail = instance_double(AuditTrail)
    allow(trail).to receive(:evidence_delivered).and_raise(ActiveRecord::StatementInvalid)

    expect { described_class.call(exchange:, by_requester: true, audit_trail: trail) }
      .to raise_error(ActiveRecord::StatementInvalid)
    expect(HeldEvidence.sole.reached_requester_at).to be_nil
  end

  # Of two withdrawals racing, the row lock lets one through.
  it 'reads the evidence under a row lock' do
    exchange.hold_evidence!(part)
    allow(HeldEvidence).to receive(:lock).and_call_original

    withdraw

    expect(HeldEvidence).to have_received(:lock)
  end

  # Refused for ever otherwise, until the sweep came.
  it 'erases evidence that no longer reads, and says it erased' do
    exchange.hold_evidence!(part)
    exchange.held_evidence.update_column(:content, 'pas du base64 !')

    expect(withdraw.error[:key]).to eq(:evidence_erased)
    expect(HeldEvidence.count).to eq(0)
    expect(AuditEvent.sole).to have_attributes(event_type: 'evidence_erased', detail: HeldEvidence::UNREADABLE)
  end

  it 'refuses evidence past the term' do
    exchange.hold_evidence!(part)

    travel_to(24.hours.from_now + 1.second) { expect(withdraw.error[:key]).to eq(:evidence_erased) }
    expect(HeldEvidence.count).to eq(1)
  end

  it 'tells evidence not yet arrived from evidence never held' do
    expect(withdraw.error[:key]).to eq(:evidence_not_arrived)

    exchange.delivered!
    expect(described_class.call(exchange:, by_requester: true).error[:key]).to eq(:evidence_not_held)
  end
end
