require 'rails_helper'

RSpec.describe CardOutcomeWording do
  subject(:wording) { described_class.new(answer:, request:) }

  let(:request) { Card::Request.new(exchange_id: 'echange-1') }
  let(:answer) { Demo::ContractAnswer.new(status: 200, payload:) }
  let(:payload) { { 'status' => 'sent' } }

  describe '#outcome' do
    # On a request with no `created_at`, which is one this register has not
    # recorded: nothing has been asked, so nothing can have waited too long.
    it 'is pending while nothing has come back' do
      expect(wording.outcome).to eq(:pending)
    end

    it 'is a refusal when the exchange failed' do
      payload.merge!('status' => 'failed', 'edmErrorCode' => 'EDM:ERR:0004')

      expect(wording.outcome).to eq(:refused)
    end

    # Chapter 4.10 §4.2, informative: no administration refused, the use of
    # OOTS is impossible.
    it 'is an unavailability when the exchange failed with no code' do
      payload['status'] = 'failed'

      expect(wording.outcome).to eq(:unavailable)
    end

    # Chapter 4.10 §2.1: the portal tells the user, and does not wait for the
    # screen's deadline to do so.
    it 'is a refusal, at once, when no evidence matched' do
      payload['status'] = 'unmatched'

      expect(wording.outcome).to eq(:refused)
    end

    # Chapter 4.9 §1: a user deciding not to use the evidence is answered an
    # empty list, which the contract says as `declined`.
    it 'says the user declined the document on the preview space' do
      payload['status'] = 'declined'

      expect(wording.outcome).to eq(:declined)
    end

    # The departure page of chapter 4.9 §5: the link the confirmation handed
    # back, and the user not yet back from following it.
    describe 'the departure page' do
      before { request.preview_address = 'https://ap.example/preview' }

      it 'stands while the user has not come back' do
        payload['status'] = 'pending'

        expect(wording.outcome).to eq(:preview)
      end

      it 'stands on a confirmation that has just been made, the state still awaiting it' do
        payload['status'] = 'preview_required'

        expect(wording.outcome).to eq(:preview)
      end

      it 'never gives up, the time spent on the preview space being the user\'s' do
        request.created_at = 1.hour.ago

        expect(wording.outcome).to eq(:preview)
      end

      # A second exchange may settle without the user coming back.
      it 'leaves as soon as the second exchange failed' do
        payload.merge!('status' => 'failed', 'edmErrorCode' => 'EDM:ERR:0004')

        expect(wording.outcome).to eq(:refused)
      end

      it 'leaves as soon as the second request could not be delivered' do
        payload['status'] = 'failed'

        expect(wording.outcome).to eq(:unavailable)
      end

      it 'leaves as soon as the user declined' do
        payload['status'] = 'declined'

        expect(wording.outcome).to eq(:declined)
      end

      it 'waits again once the user is back' do
        request.returned_at = Time.current

        expect(wording.outcome).to eq(:pending)
      end

      # Chapter 4.9 v1.2.3 §5 allows a `PUT`, which no HTML form sends.
      it 'says a link to be followed with a PUT cannot be presented' do
        request.preview_method = 'PUT'

        expect(wording.outcome).to eq(:unpresentable)
      end

      it 'decodes the fields of the form a POST sends' do
        request.preview_method = 'POST'
        request.preview_body = 'returnurl=https%3A%2F%2Ffr.example%2Fretour&returnmethod=GET'

        expect(wording).to be_preview_form
        expect(wording.preview_fields).to eq([%w[returnurl https://fr.example/retour], %w[returnmethod GET]])
      end
    end

    it 'says a confirmation that failed' do
      payload['status'] = 'preview_required'
      wording = described_class.new(answer:, request:,
        unconfirmed: { key: :demo_preview_unconfirmed, errors: ['adresse refusée'] })

      expect(wording.outcome).to eq(:unconfirmed)
    end

    # The card never holds the document: the state says it was delivered.
    it 'is delivered when the state says so' do
      payload['status'] = 'delivered'

      expect(wording.outcome).to eq(:delivered)
    end

    # Chapter 4.4 §3.3.2: the Unavailable Response settles the exchange, and the
    # portal « has an obligation to inform the user accordingly ».
    it 'is an announcement when the provider deferred the evidence' do
      payload['status'] = 'deferred'

      expect(wording.outcome).to eq(:deferred)
    end

    it 'reads a state it has nothing to say about as waiting' do
      payload['status'] = 'sent'

      expect(wording.outcome).to eq(:pending)
    end

    # The deadline is the screen's and not the exchange's: nothing bounds how
    # long an answer takes, so the zone stops asking rather than the exchange
    # stopping.
    describe 'the deadline the screen keeps' do
      subject(:wording) { described_class.new(answer:, request:, clock:) }

      let(:clock) { instance_double(Clock, now:) }
      let(:now) { request.created_at + described_class::GIVE_UP_AFTER + 1.second }

      before { request.created_at = Time.current }

      it 'gives up on a wait older than it' do
        expect(wording.outcome).to eq(:expired)
      end

      it 'is still waiting a moment before it' do
        allow(clock).to receive(:now).and_return(request.created_at + described_class::GIVE_UP_AFTER - 1.second)

        expect(wording.outcome).to eq(:pending)
      end

      # A delivery settles it whatever the clock says: an answer that arrived
      # is not a wait that ran out.
      it 'never gives up on a request the document has come back on' do
        payload['status'] = 'delivered'

        expect(wording.outcome).to eq(:delivered)
      end

      # A refusal is what happened, and saying the screen ran out of patience
      # instead would send the reader looking for an answer that was given.
      it 'leaves a refusal a refusal' do
        payload.merge!('status' => 'failed', 'edmErrorCode' => 'EDM:ERR:0004')

        expect(wording.outcome).to eq(:refused)
      end

      it 'leaves a failure of OOTS a failure of OOTS' do
        payload['status'] = 'failed'

        expect(wording.outcome).to eq(:unavailable)
      end

      it 'leaves an answer that no evidence matches a refusal' do
        payload['status'] = 'unmatched'

        expect(wording.outcome).to eq(:refused)
      end

      # The provider answered: the screen has nothing left to wait for.
      it 'leaves an announcement an announcement' do
        payload['status'] = 'deferred'

        expect(wording.outcome).to eq(:deferred)
      end

      # Counted from the return when the user went to preview the document.
      describe 'after a visit to the preview space' do
        let(:now) { request.returned_at + described_class::GIVE_UP_AFTER + 1.second }

        before do
          request.created_at = 1.hour.ago
          request.preview_address = 'https://ap.example/preview'
          request.returned_at = Time.current
        end

        it 'gives up two minutes after the return' do
          expect(wording.outcome).to eq(:expired)
        end

        it 'says an announcement received after the return' do
          payload['status'] = 'deferred'

          expect(wording.outcome).to eq(:deferred)
        end

        it 'is still waiting a moment before' do
          allow(clock).to receive(:now).and_return(request.returned_at + described_class::GIVE_UP_AFTER - 1.second)

          expect(wording.outcome).to eq(:pending)
        end
      end
    end
  end

  # The states in which the card stays in the country of its request: the zone
  # then follows that request, and offers no button to ask elsewhere.
  describe '#holds_country?' do
    it 'holds it while the exchange is under way' do
      expect(wording).to be_holds_country
    end

    it 'holds it once the document is in hand' do
      payload['status'] = 'delivered'

      expect(wording).to be_holds_country
    end

    it 'holds it while the departure page stands' do
      request.preview_address = 'https://ap.example/preview'

      expect(wording).to be_holds_country
    end

    it 'lets it go once the correspondent refused' do
      payload.merge!('status' => 'failed', 'edmErrorCode' => 'EDM:ERR:0004')

      expect(wording).not_to be_holds_country
    end

    it 'lets it go once OOTS could not deliver the request' do
      payload['status'] = 'failed'

      expect(wording).not_to be_holds_country
    end

    it 'lets it go once the provider announced the evidence for later' do
      payload['status'] = 'deferred'

      expect(wording).not_to be_holds_country
    end

    it 'lets it go once the screen gave up waiting' do
      request.created_at = 1.hour.ago

      expect(wording).not_to be_holds_country
    end

    it 'lets it go when the contract cannot say' do
      allow(answer).to receive(:status).and_return(404)

      expect(wording).not_to be_holds_country
    end
  end

  # Chapter 4.5.2: `ResponseAvailableDateTime`, which the contract publishes
  # as `responseAvailableAt`.
  describe '#announced_for' do
    before { payload['status'] = 'deferred' }

    it 'keeps the offset the date was published with' do
      payload['responseAvailableAt'] = '2026-10-23T14:05:00+02:00'

      expect(wording.announced_for).to have_attributes(utc_offset: 7200, hour: 14, min: 5)
    end

    it 'reads a date in UTC as such' do
      payload['responseAvailableAt'] = '2026-10-23T12:05:00Z'

      expect(wording.announced_for.strftime('%H:%M %:z')).to eq('12:05 +00:00')
    end

    # Chapter 4.4 §3.3.2: the Data Service gives it « optionally ».
    it 'is nothing when no date was announced' do
      expect(wording.announced_for).to be_nil
    end

    it 'is nothing when the date cannot be read' do
      payload['responseAvailableAt'] = 'demain'

      expect(wording.announced_for).to be_nil
    end
  end

  describe '#unreadable?' do
    it 'is false when the contract answered about the exchange' do
      expect(wording).not_to be_unreadable
    end

    it 'is true when the contract refused to' do
      allow(answer).to receive(:status).and_return(404)

      expect(wording).to be_unreadable
    end
  end

  # OOTS-499 RG1, CA6: why an ending is `unavailable`, and nothing for another.
  describe '#reason' do
    it 'names an exchange that failed with no code' do
      payload['status'] = 'failed'

      expect(wording.reason).to eq('exchange_failed')
    end

    it 'names a wait the card gave up on' do
      request.created_at = 1.hour.ago

      expect(wording.reason).to eq('gave_up_waiting')
    end

    it 'names a confirmation that failed' do
      payload['status'] = 'preview_required'
      wording = described_class.new(answer:, request:, unconfirmed: { key: :demo_preview_unconfirmed, errors: [] })

      expect(wording.reason).to eq('preview_unconfirmed')
    end

    it 'names a preview the card cannot present' do
      request.preview_address = 'https://ap.example/preview'
      request.preview_method = 'PUT'

      expect(wording.reason).to eq('preview_unpresentable')
    end

    it 'names an exchange the contract would not read' do
      allow(answer).to receive(:status).and_return(404)

      expect(wording.reason).to eq('exchange_unreadable')
    end

    it 'names a reading made without a call token' do
      refused = Demo::ContractAnswer.new(status: 401)

      expect(described_class.new(answer: refused, request:, tokenless: true).reason).to eq('token_route_failed')
    end

    %w[declined failed unmatched deferred sent delivered].each do |status|
      it "is nothing for a `#{status}` the correspondent or the user decided, or still under way" do
        payload.merge!('status' => status, 'edmErrorCode' => 'EDM:ERR:0004')

        expect(wording.reason).to be_nil
      end
    end
  end
end
