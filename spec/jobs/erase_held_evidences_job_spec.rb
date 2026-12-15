require 'rails_helper'

# RG6 of OOTS-357, and the line `evidence_erased`; RG12 of OOTS-394.
RSpec.describe EraseHeldEvidencesJob do
  include ActiveSupport::Testing::TimeHelpers

  let(:part) { MimePart.new(mime_type: 'application/pdf', content_id: 'cid:piece@oots', content: '%PDF') }
  let!(:exchange) { create(:exchange, :sent).tap { it.hold_evidence!(part) } }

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

  # CA12 of OOTS-394: nothing was lost of evidence that reached the requester.
  it 'journals nothing for evidence pushed, and erases it' do
    pushed = create(:exchange, :sent).tap { it.hold_evidence!(part, pushed: true) }

    travel(24.hours + 1.minute) { described_class.perform_now }

    expect(pushed.reload.held_evidence).to be_nil
    expect(AuditEvent.where(exchange_id: pushed.exchange_id)).not_to exist
  end

  it 'journals nothing for evidence its server withdrew' do
    EvidenceRequest::Withdraw.call(exchange:, by_requester: true)
    AuditEvent.delete_all

    travel(24.hours + 1.minute) { described_class.perform_now }

    expect(HeldEvidence.count).to eq(0)
    expect(AuditEvent.count).to eq(0)
  end

  # CA12: the user opening it from the card does not make it reach the requester.
  it 'journals the erasure of evidence only the card opened' do
    EvidenceRequest::Withdraw.call(exchange:, by_requester: false)

    travel(24.hours + 1.minute) { described_class.perform_now }

    expect(AuditEvent.sole.event_type).to eq('evidence_erased')
  end

  it 'says the exchange to the application log' do
    allow(Rails.logger).to receive(:info)

    travel(24.hours + 1.minute) { described_class.perform_now }

    expect(Rails.logger).to have_received(:info).with(include(exchange.exchange_id))
  end

  it 'reads the term on the exchange, the one the withdrawal refuses by' do
    exchange.update_columns(evidence_held_until: 1.minute.ago)

    described_class.perform_now

    expect(HeldEvidence.count).to eq(0)
  end

  # A withdrawal that took the row between the batch and the lock: the
  # evidence reached the requester, and nothing says it was lost.
  it 'journals nothing for evidence withdrawn meanwhile' do
    allow(HeldEvidence).to receive(:consume).and_wrap_original do |consume, **where, &block|
      HeldEvidence.where(**where).delete_all
      consume.call(**where, &block)
    end
    allow(Rails.logger).to receive_messages(info: nil, error: nil)

    travel(24.hours + 1.minute) { described_class.perform_now }

    expect(AuditEvent.count).to eq(0)
    expect(Rails.logger).not_to have_received(:info).with(include(exchange.exchange_id))
    expect(Rails.logger).not_to have_received(:error)
  end

  # The term binds whatever became of the key.
  it 'erases evidence that no longer reads, without its fingerprint' do
    exchange.held_evidence.update_column(:content, 'pas du base64 !')

    travel(24.hours + 1.minute) { described_class.perform_now }

    expect(HeldEvidence.count).to eq(0)
    expect(AuditEvent.sole).to have_attributes(event_type: 'evidence_erased', evidence_digest: nil,
      detail: HeldEvidence::UNREADABLE)
  end

  it 'leaves evidence still within the term' do
    travel(23.hours) { described_class.perform_now }

    expect(HeldEvidence.count).to eq(1)
    expect(AuditEvent.count).to eq(0)
  end

  # One row may not carry away the others, as in `ExpirePreviewSessionsJob`.
  it 'erases the evidence behind one that fails' do
    other = create(:exchange, :sent).tap { it.hold_evidence!(part) }
    trail = AuditTrail.new
    allow(AuditTrail).to receive(:new).and_return(trail)
    allow(trail).to receive(:evidence_erased).and_call_original
    allow(trail).to receive(:evidence_erased).with(hash_including(exchange:)).and_raise(ArgumentError)

    travel(24.hours + 1.minute) { expect { described_class.perform_now }.to raise_error(RowSweep::RowsFailed) }

    expect(HeldEvidence.pluck(:exchange_id)).to eq([exchange.id])
    expect(other.reload.held_evidence).to be_nil
  end

  # RG3 of OOTS-425: the count, not the mere fact of a failure.
  it 'counts every row that failed' do
    create(:exchange, :sent).tap { it.hold_evidence!(part) }
    allow(EvidenceRequest::EraseHeld).to receive(:call).and_raise(ArgumentError)
    allow(Rails.logger).to receive(:error)

    travel(24.hours + 1.minute) do
      expect { described_class.perform_now }.to raise_error(RowSweep::RowsFailed,
        "2 lignes n'ont pas pu être traitées : leur cause est au journal applicatif.")
    end

    expect(Rails.logger).to have_received(:error).with(include('Effacement impossible')).twice
  end

  # CA3 and CA4 of OOTS-425: the count reaches GoodJob, the cause only the log.
  it 'fails the run with the count alone, and logs the row with its cause' do
    allow(EvidenceRequest::EraseHeld).to receive(:call).and_raise(ArgumentError, 'Dupont Jean 1980-01-01')
    allow(Rails.logger).to receive(:error)

    travel(24.hours + 1.minute) do
      expect { described_class.perform_now }.to raise_error(RowSweep::RowsFailed) { |error|
        expect(error.message).to eq("1 ligne n'a pas pu être traitée : sa cause est au journal applicatif.")
      }
    end

    expect(Rails.logger).to have_received(:error)
      .with(include('Effacement impossible pour le justificatif gardé', 'Dupont Jean 1980-01-01'))
  end
end
