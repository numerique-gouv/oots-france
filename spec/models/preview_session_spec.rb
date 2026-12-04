require 'rails_helper'

RSpec.describe PreviewSession do
  include ActiveSupport::Testing::TimeHelpers

  let!(:session) { create(:preview_session) }
  let(:message) { instance_double(RetrievedMessageParser, raw: '<second/>', sent_at: Time.current) }

  def hold(held = session, id: 'second-message')
    held.hold!(raw: message.raw, sent_at: message.sent_at, message_id: id, answering: nil, return_location: 'https://portail.example/retour')
  end

  # CA9 of OOTS-72: read back only through the model, as `audit_events.evidence_subject`.
  it 'keeps what carries the subject encrypted at rest' do
    stored = described_class.connection.select_one("SELECT document, first_request FROM preview_sessions WHERE id = #{session.id}")

    expect(stored.values).to all(satisfy { |value| value.start_with?('{"p":') })
    expect(session.reload.document_bytes).to eq('%PDF-1.4 justificatif vu')
  end

  describe 'the first visit' do
    it 'opens within T2' do
      travel(15.minutes) { expect(session).to be_openable }
    end

    # RG8: « une première visite plus tardive » falls on a link no longer valid.
    it 'does not open past T2' do
      travel(17.minutes) { expect(session).not_to be_openable }
    end

    # RG9: a user who opened the space may come back while the link lives.
    it 'reopens past T2 once visited, while a second request keeps the link alive' do
      session.visited!
      hold

      travel(17.minutes) { expect(session.reload).to be_openable }
    end
  end

  describe 'the decision and the second request, in either order' do
    it 'holds the request without a decision, which then asks for an answer' do
      expect(hold).to be_nil
      expect(session.decide!(accepted: true)).to be(true)
    end

    it 'keeps a decision made first, which the request then reads' do
      expect(session.decide!(accepted: false)).to be(false)
      expect(hold).to eq(PreviewSession::REFUSED)
    end

    # RG9: the choice made, the link no longer restarts the interaction.
    it 'refuses a second decision' do
      session.decide!(accepted: true)

      expect(session.decide!(accepted: false)).to be_nil
      expect(session.reload.decision).to eq(PreviewSession::ACCEPTED)
    end
  end

  # OOTS-287 RG4: no document matches the user, and reading so settles the
  # outcome, nothing being decided.
  describe 'an address no document matches' do
    let!(:session) { create(:preview_session, :unmatched) }

    it 'settles the outcome once read, and says whether a second request waits' do
      expect(session.unmatched_seen!).to be(false)
      expect(session).to have_attributes(status: 'decided', decision: nil)
    end

    it 'holds the request before it is read, and answers it the outcome after' do
      expect(hold).to be_nil
      expect(session.unmatched_seen!).to be(true)
      expect(hold).to eq(described_class::UNMATCHED)
    end

    it 'offers no decision' do
      expect(session.decide!(accepted: true)).to be_nil
      expect(session.reload.status).to eq('pending')
    end

    it 'settles nothing once the address no longer opens, or already settled' do
      session.unmatched_seen!
      expect(session.unmatched_seen!).to be_nil

      travel(17.minutes) do
        late = create(:preview_session, :unmatched, issued_at: 17.minutes.ago)
        expect(late.unmatched_seen!).to be_nil
        expect(late.reload.status).to eq('pending')
      end
    end

    it 'keeps saying so once concluded' do
      session.unmatched_seen!
      session.conclude!

      expect(session.reload).to have_attributes(status: 'answered', unmatched: true, first_request: nil)
    end
  end

  it 'settles nothing by a read where a document matches' do
    expect(session.unmatched_seen!).to be_nil
    expect(session.reload.status).to eq('pending')
  end

  # Chapter 4.9 §2, steps 19-20: a failed identity check concludes an
  # address still open.
  describe 'a failed identity check' do
    it 'concludes an open address, and says whether a second request waits' do
      expect(session.fail_identification!(PreviewSession::MISMATCHED)).to be(false)
      expect(session.reload).to have_attributes(status: 'failed', identification: 'mismatched')
      expect(session).not_to be_openable
      expect(session).to be_identification_failed
    end

    it 'says a held second request now asks for an answer, and keeps it' do
      hold

      expect(session.fail_identification!(PreviewSession::UNAUTHENTICATED)).to be(true)
      expect(session.reload).to have_attributes(second_request: '<second/>', first_request: nil, document: nil)
    end

    it 'erases the subject at once' do
      session.fail_identification!(PreviewSession::MISMATCHED)

      expect(session.reload).to have_attributes(first_request: nil, document: nil, evidence_id: nil)
    end

    it 'leaves a decided address be' do
      session.decide!(accepted: true)

      expect(session.fail_identification!(PreviewSession::MISMATCHED)).to be_nil
      expect(session.reload).to have_attributes(status: 'decided', identification: nil)
    end

    # The answer gone, the address still says why.
    it 'keeps the outcome once concluded, and erases the subject' do
      session.fail_identification!(PreviewSession::MISMATCHED)
      session.conclude!

      expect(session.reload).to have_attributes(status: 'answered', identification: 'mismatched', first_request: nil)
    end

    it 'never expires, nothing being left to wait for' do
      session.fail_identification!(PreviewSession::MISMATCHED)

      travel(41.minutes) { expect(session.reload).not_to be_expired }
      expect(described_class.past_redirection).to be_empty
    end
  end

  # Chapter 4.9 §2, step 14: once the link has run out, no choice reaches it.
  it 'refuses a decision past T2' do
    travel(17.minutes) { expect(session.decide!(accepted: true)).to be_nil }

    expect(session.reload.decision).to be_nil
  end

  # OOTS-377 RG2: the deadline the page says is the one `expired?` applies.
  describe 'the deadline to decide' do
    it 'falls T2 after the issue while the second request is missing' do
      expect(session.decision_deadline).to eq(session.issued_at + 16.minutes)
      travel(16.minutes + 1.second) { expect(session.reload).to be_expired }
    end

    it 'falls T3 after the stamp of the second request once it has come' do
      session.update!(first_visited_at: Time.current, second_request: '<second/>', second_message_id: 'second',
        second_request_sent_at: 2.minutes.ago)

      expect(session.decision_deadline).to eq(session.second_request_sent_at + 40.minutes)
      travel(38.minutes - 1.second) { expect(session.reload).not_to be_expired }
      travel(38.minutes + 1.second) { expect(session.reload).to be_expired }
    end

    it 'keeps T2 while the address the second request names was never visited' do
      session.update!(second_request: '<second/>', second_message_id: 'second', second_request_sent_at: Time.current)

      expect(session.decision_deadline).to eq(session.issued_at + 16.minutes)
    end
  end

  describe 'expiry' do
    it 'expires at T2 without a second request' do
      travel(17.minutes) { expect(session).to be_expired }
    end

    # RG1 of OOTS-307: the second request does not keep alive a link nobody
    # reached within T2.
    it 'expires at T2 a link never opened, even once the second request came' do
      hold

      travel(15.minutes) { expect(session.reload).not_to be_expired }
      travel(17.minutes) do
        expect(session.reload).to be_expired
        expect(described_class.past_redirection).to eq([session])
      end
    end

    # RG3 of OOTS-307: opened within T2, the link lives until T3.
    it 'expires at T3 after the second request, the user having opened the link without deciding' do
      session.visited!
      hold

      travel(17.minutes) do
        expect(session.reload).not_to be_expired
        expect(described_class.past_redirection).to be_empty
      end
      travel(41.minutes) { expect(session.reload).to be_expired }
    end

    it 'does not expire once decided, the answer being due' do
      hold
      session.decide!(accepted: true)

      travel(41.minutes) { expect(session.reload).not_to be_expired }
    end

    # CA23: T2 and T3 apply whether or not the timeout dispositif does.
    it 'applies with the timeout dispositif off' do
      stub_const('ENV', ENV.to_h.merge(Settings::TIMEOUT_SWITCH => 'false'))

      travel(17.minutes) { expect(session).to be_expired }
    end

    it 'keeps only what answering the second request still needs' do
      hold
      travel(17.minutes) { session.expire! }

      expect(session.reload).to have_attributes(document: nil, first_request: nil, decision: nil,
        second_message_id: 'second-message')
    end
  end

  # CA9: the subject goes as the answer does; the address stays until T2 + T3.
  it 'erases the subject once concluded' do
    session.decide!(accepted: true)
    session.conclude!

    expect(session.reload).to have_attributes(status: 'answered', **PreviewSession::SUBJECT.index_with(nil))
    expect(described_class.past_retention).to be_empty
    travel(57.minutes) { expect(described_class.past_retention).to eq([session]) }
  end

  describe 'the second request it is continued by' do
    it 'is one under the same ExchangeId, on the 2.0 line' do
      expect(session.continued_by?(session.exchange_id)).to be(true)
      expect(session.continued_by?('autre')).to be(false)
    end

    it 'is any on the 1.2 line, the address alone tying the two' do
      earlier = create(:preview_session, :legacy_line)

      expect(earlier.continued_by?(nil)).to be(true)
    end

    it 'is none once answered' do
      session.conclude!

      expect(session.continued_by?(session.exchange_id)).to be(false)
    end
  end
end
