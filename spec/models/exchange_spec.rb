require 'rails_helper'

RSpec.describe Exchange do
  subject(:exchange) { create(:exchange) }

  it { is_expected.to validate_presence_of(:exchange_id) }
  it { is_expected.to validate_presence_of(:conversation_id) }
  it { is_expected.to validate_presence_of(:procedure_code) }
  it { is_expected.to validate_presence_of(:evidence_requester_id) }
  it { is_expected.to validate_uniqueness_of(:exchange_id) }
  it { is_expected.to validate_inclusion_of(:status).in_array(described_class::STATUSES) }

  it 'starts in progress' do
    expect(exchange).not_to be_settled
  end

  # The table the machine declares, asked back. Every legal transition was
  # already reachable by the order in which the interactors call these methods;
  # what none of them proved is that the illegal ones are refused, which until
  # now nothing but that order prevented.
  describe 'the legal transitions' do
    it 'names exactly the eight states the console, the seeds and the badges know' do
      expect(described_class::STATUSES)
        .to eq(%w[pending sent preview_required deferred delivered declined unmatched failed])
    end

    # Both, `sent` included: a submission repeated says the same thing twice,
    # which is not a contradiction to refuse.
    it 'lets an exchange be submitted from either state in progress' do
      expect(exchange).to handle_events(:transmit, when: :pending)
      expect(exchange).to handle_events(:transmit, when: :sent)
    end

    it 'lets any of the six answers settle an exchange in progress' do
      answers = %i[require_preview defer deliver decline match_nothing record_failure]

      expect(exchange).to handle_events(*answers, when: :pending)
      expect(exchange).to handle_events(*answers, when: :sent)
    end

    # A settled exchange is settled: nothing further arrives on it, and the
    # `IN_PROGRESS` scope leaves it out. Nothing here is presumed, so the one
    # condition that would let an answer back in does not apply.
    it 'refuses everything on an exchange an answer has settled' do
      expect(exchange)
        .to reject_events(:transmit, :require_preview, :defer, :deliver, :match_nothing, :record_failure,
          :presume_timeout, when: :delivered)
    end

    it 'refuses everything on an exchange a correspondent refused' do
      expect(exchange)
        .to reject_events(:transmit, :require_preview, :defer, :deliver, :match_nothing, :record_failure,
          :presume_timeout, when: :failed)
    end

    # A correspondent that sent us to its preview space has answered the first
    # round trip: only the portal's confirmation reopens the row, or T2 of
    # chapter 4.4.3 closes it.
    it 'refuses every answer on an exchange sent to a preview space' do
      expect(exchange)
        .to reject_events(:transmit, :require_preview, :defer, :deliver, :decline, :match_nothing,
          :record_failure, when: :preview_required)
      expect(exchange).to handle_events(:resume, :presume_timeout, when: :preview_required)
    end

    it 'refuses everything on an exchange the user declined' do
      expect(exchange)
        .to reject_events(:transmit, :require_preview, :resume, :defer, :deliver, :decline, :match_nothing,
          :record_failure, :presume_timeout, when: :declined)
    end

    it 'refuses everything on an exchange no evidence matched' do
      expect(exchange)
        .to reject_events(:transmit, :require_preview, :resume, :defer, :deliver, :decline, :match_nothing,
          :record_failure, :presume_timeout, when: :unmatched)
    end

    it 'refuses everything on an exchange answered for later' do
      expect(exchange)
        .to reject_events(:transmit, :require_preview, :defer, :deliver, :match_nothing, :record_failure,
          :presume_timeout, when: :deferred)
    end

    # Refused and not raised. The order of calls has always been what kept this
    # from happening, and turning a non-event into an exception would be a
    # change of behaviour no caller asked for.
    it 'leaves a settled exchange untouched rather than raising' do
      settled = create(:exchange, :sent).tap { |row| row.failed!(code: 'EDM:ERR:0004', description: 'Absent') }

      expect { settled.delivered! }.not_to raise_error
      expect(settled.reload).to have_attributes(status: 'failed', edm_error_code: 'EDM:ERR:0004')
    end

    # The one exception, and the reason the condition is written on the
    # transition rather than argued in a method: a guess is refutable where a
    # fact is not.
    it 'lets an answer through to a failure this side only presumed' do
      presumed = create(:exchange, :sent).tap(&:expire!)

      expect(described_class.find(presumed.id).delivered!.status).to eq('delivered')
    end

    it 'lets the answer that no evidence matches refute a presumed failure, clearing its code' do
      presumed = create(:exchange, :sent).tap(&:expire!)

      expect(described_class.find(presumed.id).unmatched!.reload)
        .to have_attributes(status: 'unmatched', edm_error_code: nil, error_description: nil, presumed_at: nil)
    end

    it 'leaves a failure this side did not presume as it was' do
      failed = create(:exchange, :sent).tap { |row| row.failed!(code: 'EDM:ERR:0004', description: 'Absent') }

      expect(failed.unmatched!.reload).to have_attributes(status: 'failed', edm_error_code: 'EDM:ERR:0004')
    end

    # Giving up overrules nothing — not even an earlier guess, which would
    # otherwise move `presumed_at` forward for ever.
    it 'refuses to presume a timeout twice' do
      presumed = create(:exchange, :sent).tap(&:expire!)

      expect { presumed.expire! }.not_to change { presumed.reload.presumed_at }
    end

    # The other half of the guarantee, and the one an illegal transition must
    # not be confused with: a transition the table admits but the validations
    # refuse has to raise, never to be swallowed. A correspondent chooses this
    # address and a browser follows it, so nothing may persist one the parser
    # would have rejected.
    it 'raises rather than settle for a preview location no browser should follow' do
      expect { create(:exchange, :sent).preview_required!('ftp://ailleurs.example.si/espace') }
        .to raise_error(StateMachines::InvalidTransition, /preview_location|adresse/i)
    end

    it 'leaves the exchange as it was when the validations refuse' do
      exchange = create(:exchange, :sent)

      suppress(StateMachines::InvalidTransition) { exchange.preview_required!('ftp://ailleurs.example.si') }

      expect(exchange.reload).to have_attributes(status: 'sent', preview_location: nil)
    end
  end

  # Chapter 4.4 separates the two, so the row must keep them apart: a refactor
  # that aliased one column onto the other would pass every other example here.
  it 'keeps the exchange and the conversation as two distinct identifiers' do
    expect(exchange.exchange_id).not_to eq(exchange.conversation_id)
  end

  # `R-EDM-ebMS-017` and `-037` are FATAL, and bind whoever emits: this side
  # must not put anything but a UUID in a header it writes.
  describe 'the shape of the identifiers' do
    it 'refuses an exchange identifier that is not a UUID on what France sends' do
      expect(build(:exchange, exchange_id: 'pas-un-uuid')).not_to be_valid
    end

    it 'refuses a conversation identifier that is not a UUID on what France sends' do
      expect(build(:exchange, conversation_id: 'pas-un-uuid')).not_to be_valid
    end

    it 'says so in French' do
      malformed = build(:exchange, conversation_id: 'pas-un-uuid')
      malformed.validate

      expect(malformed.errors.full_messages).to include(/UUID/)
    end

    # The rules bind the emitter, not the correspondent: an exchange nobody
    # could record is an exchange nobody can account for afterwards. What
    # refuses a malformed message is workstream 5 of `docs/reste_à_faire.md`,
    # and is not this validation's job.
    it 'accepts what a correspondent wrote on an exchange France received' do
      received = build(:exchange, incoming: true, exchange_id: 'venu-d-ailleurs',
        conversation_id: 'venue-d-ailleurs')

      expect(received).to be_valid
    end
  end

  # This is what the process-local emitter could not do: a notification handled
  # by one worker settles an exchange another worker opened.
  describe 'settling' do
    it 'records the evidence as delivered' do
      exchange.delivered!

      expect(exchange).to be_settled
      expect(exchange.settled_at).to be_present
    end

    # Not a failure: an instruction to send the user somewhere before asking
    # again. Chapter 4.9 resumes from here.
    it 'records where to send the user when a preview is required' do
      exchange.preview_required!('https://previsualisation.example.si/espace')

      expect(exchange).to have_attributes(
        status: 'preview_required',
        preview_location: 'https://previsualisation.example.si/espace',
      )
      expect(exchange).to be_settled
    end

    it 'records the EDM code when the correspondent refused' do
      exchange.failed!(code: 'EDM:ERR:0004', description: 'EDM:ERR:0004 : Object not found')

      expect(exchange).to have_attributes(status: 'failed', edm_error_code: 'EDM:ERR:0004')
    end
  end

  # Chapter 4.4, table 4.4.3: past the interval it configures, an exchange this
  # side opened and nobody answered is a failure, not a wait.
  describe 'expiring' do
    include ActiveSupport::Testing::TimeHelpers

    # `include` and not `contain_exactly`: the scope answers for the whole table,
    # and the end-to-end scenarios commit their own exchanges into the test
    # database — `Cucumber::Rails::World.use_transactional_tests` is false there.
    # An example may only speak for the rows it made.
    it 'takes an outgoing exchange nobody has settled' do
      overdue = create(:exchange, :sent, created_at: Settings.requester_timeout.ago - 1.minute)

      expect(described_class.expired).to include(overdue)
    end

    it 'takes one still waiting to be submitted, which nobody will answer either' do
      overdue = create(:exchange, created_at: Settings.requester_timeout.ago - 1.minute)

      expect(described_class.expired).to include(overdue)
    end

    it 'leaves an exchange already settled, however old' do
      settled = %i[delivered failed preview_required].map do |outcome|
        create(:exchange, outcome, created_at: Settings.requester_timeout.ago - 1.day)
      end

      expect(described_class.expired).not_to include(*settled)
    end

    # Counted from the stamp the sending gateway put on the message, and not
    # from our reception — see `Exchange` for why.
    it 'takes an exchange a correspondent addressed to France and nobody answered' do
      received = create(:exchange, :received, created_at: Time.current,
        ebms_sent_at: Settings.requester_timeout.ago - 1.minute)

      expect(described_class.expired).to include(received)
    end

    # Chapter 4.9 §3: a preview withholds the answer until the user decides,
    # and T3 bounds that wait; the other exchanges still expire.
    it 'leaves a received exchange a preview holds, and only that one' do
      held, overdue = Array.new(2) do
        create(:exchange, :received, ebms_sent_at: Settings.requester_timeout.ago - 1.minute)
      end
      create(:preview_session, answering_exchange_id: held.exchange_id)

      expect(described_class.expired).to include(overdue)
      expect(described_class.expired).not_to include(held)
    end

    # The identity check failed with the second request held: its refusal is
    # still to be sent, and the row stays out of the sweep until it is.
    it 'leaves a received exchange whose failed preview still owes its answer' do
      held, overdue = Array.new(2) do
        create(:exchange, :received, ebms_sent_at: Settings.requester_timeout.ago - 1.minute)
      end
      preview = create(:preview_session, answering_exchange_id: held.exchange_id, second_request: '<second/>')
      preview.fail_identification!(PreviewSession::MISMATCHED)

      expect(described_class.expired).to include(overdue)
      expect(described_class.expired).not_to include(held)
    end

    it 'leaves a received exchange the correspondent stamped a moment ago' do
      recent = create(:exchange, :received, ebms_sent_at: 1.minute.ago,
        created_at: Settings.requester_timeout.ago - 1.day)

      expect(described_class.expired).not_to include(recent)
    end

    it 'leaves a received exchange an answer has settled' do
      answered = create(:exchange, :received, :delivered,
        ebms_sent_at: Settings.requester_timeout.ago - 1.day)

      expect(described_class.expired).not_to include(answered)
    end

    # A comparison against `NULL` is never true, which is what leaves alone the
    # exchanges opened before the column and the ones whose header could not be
    # read — the sweep has nothing to count from on either.
    it 'leaves a received exchange carrying no stamp, however old' do
      unstamped = create(:exchange, :received, ebms_sent_at: nil, created_at: 1.year.ago)

      expect(described_class.expired).not_to include(unstamped)
    end

    # The stamp decides one direction and the opening the other: where France
    # asks, the opening *is* its emission, and nothing writes a stamp there.
    it 'counts an outgoing exchange from its opening whatever stamp it bears' do
      stamped = create(:exchange, :sent, created_at: 1.minute.ago,
        ebms_sent_at: Settings.requester_timeout.ago - 1.day)

      expect(described_class.expired).not_to include(stamped)
    end

    it 'leaves one sitting exactly on the cutoff' do
      freeze_time do
        borderline = create(:exchange, :sent, created_at: Settings.requester_timeout.ago)

        expect(described_class.expired).not_to include(borderline)
      end
    end

    it 'leaves a received one stamped exactly on the cutoff' do
      freeze_time do
        borderline = create(:exchange, :received, ebms_sent_at: Settings.requester_timeout.ago)

        expect(described_class.expired).not_to include(borderline)
      end
    end

    # Chapter 4.4.3 lets a deployment provide no timeout handling at all, and
    # « If an Online Procedure Portals implements timeout, then it shall
    # generate a timeout error » is then a conditional with a false antecedent:
    # exchanges wait, as they would with no timeout configured, rather than
    # failing at a term set infinitely far away.
    context 'when the deployment provides no timeout handling' do
      before { allow(Settings).to receive(:timeout_enabled?).and_return(false) }

      it 'takes no exchange, however long nobody has answered' do
        overdue = create(:exchange, :sent, created_at: 1.year.ago)

        expect(described_class.expired).not_to include(overdue)
      end

      it 'takes no received exchange either' do
        overdue = create(:exchange, :received, ebms_sent_at: 1.year.ago)

        expect(described_class.expired).not_to include(overdue)
      end

      # `none` and not an impossible condition, which would still read an
      # interval such a deployment has no reason to configure.
      it 'reads no interval to say so' do
        allow(Settings).to receive(:requester_timeout).and_raise(ConfigurationError, 'DELAI_EXPIRATION_REQUETEUR_MINUTES')

        expect { described_class.expired.load }.not_to raise_error
      end
    end

    # One code covers two different things — a correspondent that stayed silent,
    # and an exchange nothing here ever got round to answering — so the sentence
    # is all an operator has to tell them apart.
    it 'names the correspondent where France was the one waiting' do
      exchange.expire!

      expect(exchange.error_description).to eq("Le correspondant n'a pas répondu dans le délai imparti.")
    end

    # The four columns of a closure, asked of this direction too: only the
    # sentence is chosen on it, and only an example says so.
    it 'names the exchange itself where France was the one to answer' do
      received = create(:exchange, :received)

      received.expire!

      expect(received).to have_attributes(
        status: 'failed',
        edm_error_code: 'EDM:ERR:0005',
        error_description: "L'échange n'a pas été traité dans le délai imparti.",
      )
      expect(received.presumed_at).to be_present
    end

    # The same code a correspondent that times out on us would have answered:
    # who noticed the timeout must not change how the exchange reads.
    it 'reads as a failure under EDM:ERR:0005' do
      exchange.expire!

      expect(exchange).to have_attributes(
        status: 'failed',
        edm_error_code: 'EDM:ERR:0005',
      )
      expect(exchange.settled_at).to be_present
    end

    it 'leaves alone an exchange a response settled first' do
      exchange.delivered!

      described_class.find(exchange.id).expire!

      expect(exchange.reload).to have_attributes(status: 'delivered', edm_error_code: nil)
    end

    # `EDM:ERR:0005` is a code a correspondent answers too, and France answers it
    # itself to a request that reached its deadline. Only what `expire!` wrote
    # is a presumption, and only the record says so.
    it 'reads no presumption into an answer carrying the very same code' do
      exchange.failed!(code: 'EDM:ERR:0005', description: 'Exceeding timeout period')

      described_class.find(exchange.id).failed!(code: 'EDM:ERR:0003', description: 'Rejouée')

      expect(exchange.reload.edm_error_code).to eq('EDM:ERR:0005')
    end

    it 'forgets the presumption once an answer has refuted it' do
      exchange.expire!

      described_class.find(exchange.id).delivered!

      expect(exchange.reload.presumed_at).to be_nil
    end

    # The other way round: an answer arrives on an exchange this side had given
    # up on, and settles it.
    it 'lets an answer overrule the guess' do
      exchange.expire!

      described_class.find(exchange.id).delivered!

      expect(exchange.reload).to have_attributes(status: 'delivered', edm_error_code: nil,
        error_description: nil)
    end

    # Every answer, not only the delivery — and a refusal is the likeliest of
    # them, a correspondent answering at last that it holds nothing. An exchange
    # that stops failing on our guess must name the failure it was told of, or
    # none at all.
    it 'clears what the guess wrote when a preview is asked for instead' do
      exchange.expire!

      described_class.find(exchange.id).preview_required!('https://previsualisation.example.si/espace')

      expect(exchange.reload).to have_attributes(status: 'preview_required', edm_error_code: nil,
        error_description: nil, presumed_at: nil)
    end

    it 'lets a refusal that arrives at last replace the guess' do
      exchange.expire!

      described_class.find(exchange.id).failed!(code: 'EDM:ERR:0004', description: 'Object not found')

      expect(exchange.reload).to have_attributes(edm_error_code: 'EDM:ERR:0004',
        error_description: 'Object not found', presumed_at: nil)
    end
  end

  # Chapter 4.5.2: a correspondent announcing the evidence for later has
  # answered, and the portal comes back with a new Evidence Request « at the
  # time of availability ». So the exchange ends here, carrying the date.
  describe 'deferring' do
    subject(:exchange) { create(:exchange, :sent) }

    let(:announced) { Time.zone.parse('2026-09-01T08:00:00Z') }

    it 'records the announced date and settles the exchange' do
      exchange.deferred!(announced)

      expect(exchange).to have_attributes(status: 'deferred', response_available_at: announced)
      expect(exchange.settled_at).to be_present
      expect(exchange).to be_settled
    end

    it 'is not an error, and names none' do
      exchange.deferred!(announced)

      expect(exchange).to have_attributes(edm_error_code: nil, error_description: nil)
    end

    # An announcement is a response, so it refutes the guess the sweep wrote —
    # the same way a delivery or a refusal does.
    it 'overrules a presumed expiry' do
      exchange.expire!

      described_class.find(exchange.id).deferred!(announced)

      expect(exchange.reload).to have_attributes(status: 'deferred', edm_error_code: nil,
        error_description: nil, presumed_at: nil)
    end

    it 'leaves alone an exchange a response settled first' do
      exchange.delivered!

      described_class.find(exchange.id).deferred!(announced)

      expect(exchange.reload).to have_attributes(status: 'delivered', response_available_at: nil)
    end

    # `IN_PROGRESS` leaves the state out, so the sweep never reaches it — which
    # is what keeps an exchange from being called a failure until a date that
    # may be weeks away.
    it 'is never picked up by the expiry sweep, however old' do
      exchange.deferred!(announced)
      exchange.update_columns(created_at: 1.year.ago)

      expect(described_class.expired).not_to include(exchange)
    end
  end

  # OOTS-357.
  describe 'holding the evidence' do
    include ActiveSupport::Testing::TimeHelpers

    let(:exchange) { create(:exchange, :sent) }
    let(:part) { MimePart.new(mime_type: 'application/pdf', content_id: 'cid:piece@oots', content: "%PDF\xFF".b) }

    it 'settles the exchange delivered, with the term of the withdrawal' do
      freeze_time do
        exchange.hold_evidence!(part)

        expect(exchange.reload).to have_attributes(status: 'delivered', evidence_held_until: 24.hours.from_now)
        expect(exchange.held_evidence.part).to eq(part)
      end
    end

    # A transition the exchange no longer admits holds nothing, as it settles
    # nothing.
    it 'holds nothing for an exchange that takes no delivery' do
      exchange.update_columns(status: 'declined')

      expect(exchange.hold_evidence!(part)).to be(false)
      expect(HeldEvidence.count).to eq(0)
      expect(exchange.reload).to have_attributes(status: 'declined', evidence_held_until: nil)
    end

    it 'awaits a withdrawal while the evidence is held and the term not reached' do
      exchange.hold_evidence!(part)
      expect(exchange.evidence_awaiting_withdrawal?).to be(true)

      travel_to(24.hours.from_now + 1.second) { expect(exchange.evidence_awaiting_withdrawal?).to be(false) }

      exchange.held_evidence.destroy!
      expect(exchange.evidence_awaiting_withdrawal?).to be(false)
    end

    it 'goes with its exchange' do
      exchange.hold_evidence!(part)

      exchange.delete

      expect(HeldEvidence.count).to eq(0)
    end
  end

  # Two workers, each holding its own instance of the row: the pattern the rest
  # of this file uses, and the only one that reproduces what threads would.
  describe 'claiming a delivery' do
    include ActiveSupport::Testing::TimeHelpers

    it 'lets one worker through and turns the other away' do
      expect(exchange.claim_delivery!).to be(true)

      expect(described_class.find(exchange.id).claim_delivery!).to be(false)
    end

    # `EvidenceForwarder` sets no deadline and retries twice, so a handover may
    # run long. What keeps it from being overtaken is the lease, and nothing
    # about the exchange it is taken on.
    it 'holds a reservation younger than its lease' do
      exchange.update_columns(delivering_at: Settings.delivery_lease.ago + 1.minute)

      expect(described_class.find(exchange.id).claim_delivery!).to be(false)
    end

    it 'lets a reservation go once it is past its lease' do
      exchange.update_columns(delivering_at: Settings.delivery_lease.ago - 1.minute)

      expect(described_class.find(exchange.id).claim_delivery!).to be(true)
    end

    # `IncomingMessage::SettleExchange` lets a late answer through on an
    # exchange the sweep gave up on, so two arriving at once both reach the
    # handover: the reservation is the whole of what keeps the evidence from
    # going over twice, and giving up on the exchange must not release it.
    it 'holds a fresh reservation on an exchange the sweep gave up on' do
      exchange.update_columns(created_at: Settings.requester_timeout.ago - 1.day)
      exchange.expire!
      exchange.claim_delivery!

      expect(described_class.find(exchange.id).claim_delivery!).to be(false)
    end

    # The bound is exclusive, like the one `expired` applies: a reservation
    # sitting exactly on it has not passed it.
    it 'holds one sitting exactly on the cutoff' do
      freeze_time do
        exchange.update_columns(delivering_at: Settings.delivery_lease.ago)

        expect(described_class.find(exchange.id).claim_delivery!).to be(false)
      end
    end

    # The lease is a guard on two workers and not a timeout of chapter 4.4.3, so
    # it holds whether or not the deployment provides the dispositif — and this
    # is what says so: reading the requester interval at all would break a
    # deployment that configures none.
    it 'reserves without reading the interval it used to borrow' do
      allow(Settings).to receive(:requester_timeout).and_raise(ConfigurationError, 'DELAI_EXPIRATION_REQUETEUR_MINUTES')

      expect(exchange.claim_delivery!).to be(true)
    end
  end

  describe 'the preview location' do
    # Last line of defence on a value a foreign correspondent chose, which is
    # rendered as a link target in a user's browser.
    it 'refuses a scheme that is not http or https' do
      exchange.preview_location = 'javascript:alert(document.domain)'

      expect(exchange).not_to be_valid
    end

    it 'accepts an https address' do
      exchange.preview_location = 'https://previsualisation.example.si/espace'

      expect(exchange).to be_valid
    end

    # `Exchange` is the one persisted record, so its translations live under
    # `activerecord` and not `activemodel`. Misfiled, the validation still fires
    # but the message falls back to Rails' generic one — which nothing would
    # notice without reading it out.
    it 'says so in French' do
      exchange.preview_location = 'javascript:alert(1)'
      exchange.valid?

      expect(exchange.errors.full_messages)
        .to eq(["L'adresse de prévisualisation doit être une adresse http ou https"])
    end
  end

  # Chapter 4.9 on the side that asks: the portal confirms, the second request
  # goes out under a return address, and T2 then T3 of chapter 4.4.3 bound the
  # two waits in place of T1.
  describe 'a preview France asked for' do
    include ActiveSupport::Testing::TimeHelpers

    let(:awaiting) { create(:exchange, :preview_required) }

    def confirm(exchange, token: '3f2c1a4e-5b6d-4e7f-8a9b-0c1d2e3f4a5b')
      exchange.confirm_preview!(return_token: token, resume_location: 'https://demarche.example.fr/reprise')
    end

    it 'reopens the row for the second request, under its return address' do
      expect(confirm(awaiting)).to be(true)
      expect(awaiting.reload).to have_attributes(status: 'pending', settled_at: nil,
        resume_location: 'https://demarche.example.fr/reprise',
        return_location: "#{Settings.oots_france_url}/retour/3f2c1a4e-5b6d-4e7f-8a9b-0c1d2e3f4a5b")
      expect(awaiting).to be_preview_confirmed
    end

    # The lock of `fire` decides between two confirmations, and the second is
    # told so rather than overwriting the first one's return address.
    it 'refuses a second confirmation' do
      confirm(awaiting)

      expect(confirm(described_class.find(awaiting.id), token: 'd1e2f3a4-b5c6-4d7e-8f9a-0b1c2d3e4f5a')).to be(false)
      expect(awaiting.reload.return_token).to eq('3f2c1a4e-5b6d-4e7f-8a9b-0c1d2e3f4a5b')
    end

    it 'refuses to confirm an exchange T2 has closed' do
      awaiting.expire!

      expect(confirm(described_class.find(awaiting.id))).to be(false)
    end

    # RG13 of OOTS-67: the silence is the portal's, and the description must not
    # impute it to the correspondent.
    it 'says, when T2 closes it, that the portal never confirmed' do
      awaiting.expire!

      expect(awaiting.reload).to have_attributes(status: 'failed', edm_error_code: 'EDM:ERR:0005',
        error_description: I18n.t('models.exchange.expired.unconfirmed'))
    end

    # Chapter 4.9 §1: the user used nothing, and the second response says so
    # with an empty list.
    it 'ends declined, with no error' do
      declined = create(:exchange, :preview_confirmed).declined!

      expect(declined.reload).to have_attributes(status: 'declined', edm_error_code: nil)
    end

    describe 'the return address' do
      it 'is not open before the second request has gone' do
        confirm(awaiting)

        expect(awaiting.reload).not_to be_return_open
      end

      it 'is open once it has, and stays so for T3' do
        expect(create(:exchange, :preview_confirmed,
          preview_confirmed_at: Settings.requester_decision_timeout.ago + 1.minute)).to be_return_open
      end

      it 'stays open once the exchange has settled' do
        expect(create(:exchange, :preview_confirmed, :delivered)).to be_return_open
      end

      it 'closes past T3' do
        expect(create(:exchange, :preview_confirmed,
          preview_confirmed_at: Settings.requester_decision_timeout.ago - 1.minute)).not_to be_return_open
      end
    end

    describe 'expiring' do
      it 'takes an exchange the portal has not confirmed within T2' do
        overdue = create(:exchange, :preview_required, settled_at: Settings.requester_redirection_timeout.ago - 1.minute)

        expect(described_class.expired).to include(overdue)
      end

      it 'leaves one T2 still covers' do
        recent = create(:exchange, :preview_required, settled_at: Settings.requester_redirection_timeout.ago + 1.minute,
          created_at: 1.day.ago)

        expect(described_class.expired).not_to include(recent)
      end

      # France answering holds its own preview in `PreviewSession`, and its
      # T2 there.
      it "leaves a received exchange sent to France's own preview space" do
        received = create(:exchange, :received, :preview_required, settled_at: 1.day.ago)

        expect(described_class.expired).not_to include(received)
      end

      # T1 gives way to T3 once the second request is out, counted from the
      # confirmation rather than from the opening.
      it 'waits T3 for the second response, however old the first request' do
        waiting = create(:exchange, :preview_confirmed, created_at: 1.day.ago,
          preview_confirmed_at: Settings.requester_decision_timeout.ago + 1.minute)

        expect(described_class.expired).not_to include(waiting)
      end

      it 'takes a second request unanswered past T3' do
        overdue = create(:exchange, :preview_confirmed,
          preview_confirmed_at: Settings.requester_decision_timeout.ago - 1.minute)

        expect(described_class.expired).to include(overdue)
      end

      # CA14 of OOTS-67: T2 and T3 close exchanges under the dispositif only.
      it 'takes neither where the deployment provides no timeout handling' do
        allow(Settings).to receive(:timeout_enabled?).and_return(false)
        unconfirmed = create(:exchange, :preview_required, settled_at: 1.year.ago)
        unanswered = create(:exchange, :preview_confirmed, preview_confirmed_at: 1.year.ago)

        expect(described_class.expired).not_to include(unconfirmed, unanswered)
      end

      # A late answer to the second request refutes the presumption as it does
      # for the first.
      it 'lets a second response that arrives late settle the exchange' do
        overdue = create(:exchange, :preview_confirmed, preview_confirmed_at: 1.day.ago).tap(&:expire!)

        expect(described_class.find(overdue.id).delivered!.status).to eq('delivered')
      end
    end

    # RG1 of OOTS-369. The sweep reads its batch without a lock: what reached
    # the row since is read again under the lock, against the same scope.
    describe '#expire_if_due!' do
      let(:overdue) { create(:exchange, :preview_required, settled_at: Settings.requester_redirection_timeout.ago - 1.minute) }

      it 'presumes the timeout of an exchange still overdue' do
        overdue.expire_if_due!

        expect(overdue.reload).to have_attributes(status: 'failed', edm_error_code: 'EDM:ERR:0005',
          error_description: I18n.t('models.exchange.expired.unconfirmed'))
        expect(overdue).to be_presumed
      end

      it 'leaves an exchange the portal confirmed since it was read' do
        read_by_the_sweep = described_class.find(overdue.id)
        confirm(overdue)

        read_by_the_sweep.expire_if_due!

        expect(overdue.reload).to have_attributes(status: 'pending', edm_error_code: nil, presumed_at: nil)
      end

      it 'leaves an exchange an answer settled since it was read' do
        stale = create(:exchange, :sent, created_at: Settings.requester_timeout.ago - 1.minute)
        read_by_the_sweep = described_class.find(stale.id)
        stale.delivered!

        read_by_the_sweep.expire_if_due!

        expect(stale.reload).to have_attributes(status: 'delivered', edm_error_code: nil)
      end
    end
  end

  # The fallback sweep can pick up a message the push notification also
  # delivered. Both workers load their own instance, so a guard that reads the
  # status off memory and then writes lets both through.
  it 'refuses to settle an exchange another worker has already settled' do
    exchange.delivered!
    seen_by_another_worker = described_class.find(exchange.id)

    seen_by_another_worker.failed!(code: 'EDM:ERR:0004', description: 'trop tard')

    expect(exchange.reload).to have_attributes(status: 'delivered', edm_error_code: nil)
  end

  # A procedure belongs to the country that requests, and the solicited country
  # is the one the evidence is asked of: `incoming` says which of `country_code`
  # and France holds each role.
  describe 'the two countries an exchange stands between' do
    it 'has France asking a correspondent when France asks' do
      expect(build(:exchange, incoming: false, country_code: 'FI')).to have_attributes(
        requester_country_code: Settings.common_services_country_code,
        solicited_country_code: 'FI',
      )
    end

    it 'has a correspondent asking France when France answers' do
      expect(build(:exchange, incoming: true, country_code: 'BE')).to have_attributes(
        requester_country_code: 'BE',
        solicited_country_code: Settings.common_services_country_code,
      )
    end
  end

  # What an outgoing exchange always knows, a received one may not: a body too
  # malformed to read names nothing at all.
  it 'requires of an outgoing exchange what only it always knows' do
    expect(build(:exchange, incoming: false, country_code: nil)).not_to be_valid
    expect(build(:exchange, incoming: true, country_code: nil, procedure_code: nil,
      evidence_requester_id: nil)).to be_valid
  end

  # The direction does not turn round: both readings of `country_code` depend on
  # it, and a received exchange calling itself outgoing would name France as the
  # requester.
  it 'refuses to change direction once it is open' do
    exchange = create(:exchange, incoming: true, country_code: 'BE')

    expect { exchange.update!(incoming: false) }
      .to raise_error(ActiveRecord::ReadonlyAttributeError)
    expect(exchange.reload.requester_country_code).to eq('BE')
  end

  # Eight write sites for two columns, and no source agrees on case: both
  # filters upcase what they are asked.
  it 'upcases the country whoever wrote it' do
    expect(create(:exchange, country_code: 'fi').country_code).to eq('FI')
  end

  # Neither `dependent:` nor a database constraint: the two lifetimes are
  # independent, and a legal trace does not fall with the state it relates.
  it 'keeps its journal when it is destroyed' do
    exchange = create(:exchange)
    create(:audit_event, exchange_id: exchange.exchange_id)

    exchange.destroy!

    expect(AuditEvent.count).to eq(1)
  end

  # Chapter 4.4 correlates a response to its request by this identifier, and
  # the exchange is the only thing that remembers which one it sent.
  # `R-EDM-ebMS-019` names `ExchangeId` among the four properties of a 2.0
  # header alone, so an exchange conducted on the earlier line wears an
  # identifier no message ever carried.
  describe '#minted_identifier?' do
    it 'is true of an exchange conducted on the 1.2 line' do
      expect(build(:exchange, :legacy_line)).to be_minted_identifier
    end

    it 'is false of an exchange conducted in 2.0, whose header names it' do
      expect(build(:exchange)).not_to be_minted_identifier
    end

    # Nothing says which line it would have run on, so nothing is warned of.
    it 'is false of an exchange whose version was never settled' do
      expect(build(:exchange, :unsettled_line)).not_to be_minted_identifier
    end

    # Derived from the predicate the header asks and not from a second criterion
    # written beside it: whichever lines France comes to speak, the console and
    # `app/templates/ebms_header.xml.erb` answer this question the same way.
    it 'says the opposite of what the header says, on every line France speaks' do
      EdmSpecification::SPOKEN.each do |spoken|
        exchange = build(:exchange, specification: spoken)

        expect(exchange.minted_identifier?).to eq(!spoken.exchange_named_in_header?)
      end
    end
  end

  describe '#answers?' do
    subject(:exchange) { build(:exchange, request_id: 'urn:uuid:11111111-1111-4111-8111-111111111111') }

    it 'recognises the identifier it sent' do
      expect(exchange.answers?('urn:uuid:11111111-1111-4111-8111-111111111111')).to be(true)
    end

    it 'refuses an identifier that is not the one it sent' do
      expect(exchange.answers?('urn:uuid:22222222-2222-4222-8222-222222222222')).to be(false)
    end

    # Unknown is not different: exchanges opened before the column existed carry
    # nothing to compare against, and refusing them would break the ones in
    # flight at deployment.
    context 'when the exchange recorded no identifier' do
      subject(:exchange) { build(:exchange, request_id: nil) }

      it 'accepts what it cannot compare' do
        expect(exchange.answers?('urn:uuid:22222222-2222-4222-8222-222222222222')).to be(true)
      end
    end
  end

  # RG15 of OOTS-200: what ties a message that has just arrived to the exchange
  # it belongs to, now that the `ExchangeId` is a property of one line only.
  describe '.correlate' do
    subject(:found) { described_class.correlate(exchange_id:, request_id:, conversation_id:) }

    let(:exchange_id) { nil }
    let(:request_id) { nil }
    let(:conversation_id) { nil }

    it 'takes the exchange identifier where the message carries one' do
      named = create(:exchange)
      create(:exchange, request_id: 'urn:uuid:11111111-1111-4111-8111-111111111111')

      expect(described_class.correlate(exchange_id: named.exchange_id, request_id: nil)).to eq(named)
    end

    # Whichever side opened it: the end-to-end scenario loops through a single
    # gateway, where France is both correspondents and one identifier names both.
    it 'takes it without regard to the direction' do
      outgoing = create(:exchange, incoming: false)

      expect(described_class.correlate(exchange_id: outgoing.exchange_id, request_id: nil)).to eq(outgoing)
    end

    context 'when the message names no exchange, as the 1.2 line does not' do
      let(:request_id) { 'urn:uuid:4ffb5281-179d-4578-adf2-39fd13ccc797' }

      it 'takes the request the exchange was opened on' do
        asked = create(:exchange, :legacy_line, request_id:)
        create(:exchange, :legacy_line)

        expect(found).to eq(asked)
      end

      # An exchange records none until something is sent on it, and a row with
      # nothing to compare against must not answer for a request it never made.
      it 'takes none where no exchange records that request' do
        create(:exchange, :legacy_line)

        expect(found).to be_nil
      end
    end

    context 'when the message names neither, and offers its conversation' do
      let(:conversation_id) { '5fe50e16-d6b8-4005-b5ec-0ab097f34448' }

      it 'takes the one exchange of that conversation still underway' do
        waiting = create(:exchange, :sent, :legacy_line, conversation_id:)
        create(:exchange, :legacy_line, conversation_id:).tap(&:delivered!)

        expect(found).to eq(waiting)
      end

      # Chapter 4.7 v1.2.3 §2.5 ties a conversation to one authenticated user's
      # session and not to one exchange, so two underway leave undecided which
      # of them a message belongs to.
      it 'takes none where two of that conversation are underway' do
        2.times { create(:exchange, :sent, :legacy_line, conversation_id:) }

        expect(found).to be_nil
      end

      # Offered by whoever settles an exchange, and withheld by whoever opens
      # one: a request arriving opens an exchange of its own rather than adopting
      # one that merely happens to be underway.
      it 'takes none where the caller withholds the conversation' do
        create(:exchange, :sent, :legacy_line, conversation_id:)

        expect(described_class.correlate(exchange_id: nil, request_id: nil)).to be_nil
      end
    end
  end

  describe 'a request that did not reach the correspondent' do
    let(:exchange) { create(:exchange, :sent) }
    let(:refusal) { DeliveryError.new(code: 'EBMS_0003', detail: 'No matching party found') }
    let(:outage) { DeliveryError.new(code: 'EBMS_0005', detail: 'Connection refused') }

    # Chapter 4.5.3 gives its eight codes to a server handling a request, and
    # this request never reached one.
    it 'closes on a refusal of the access point as a presumption, with no EDM code' do
      exchange.refused_by_access_point!(refusal)

      expect(exchange.reload).to have_attributes(
        status: 'failed', edm_error_code: nil,
        error_description: "Le point d'accès du correspondant a refusé la requête (EBMS:0003 : No matching party found).",
      )
      expect(exchange).to be_presumed
    end

    it 'remembers what the gateway called the request it submitted' do
      exchange.sent!('message-passerelle')

      expect(exchange.reload.request_message_id).to eq('message-passerelle')
    end

    # The first request of a preview was answered, so it was delivered: only
    # the second can still fail to arrive.
    it 'remembers the second request of a preview in place of the first' do
      exchange = create(:exchange, request_message_id: 'premiere-requete')

      exchange.sent!('seconde-requete')

      expect(exchange.reload.request_message_id).to eq('seconde-requete')
    end

    # A correspondent that corrected its PMode within the gateway's retries
    # receives the request and answers it.
    it 'lets an answer refute the refusal and settle the exchange' do
      exchange.refused_by_access_point!(refusal)

      described_class.find(exchange.id).delivered!

      expect(exchange.reload).to have_attributes(status: 'delivered', error_description: nil, presumed_at: nil)
    end

    it 'turns the refusal into a fact once the gateway gives up' do
      exchange.refused_by_access_point!(refusal)

      described_class.find(exchange.id).undelivered!(refusal)

      expect(exchange.reload).to have_attributes(
        status: 'failed', presumed_at: nil,
        error_description: 'La passerelle a renoncé à remettre la requête (EBMS:0003 : No matching party found).',
      )
    end

    it 'lets no answer through once the gateway has given up' do
      exchange.undelivered!(outage)

      described_class.find(exchange.id).delivered!

      expect(exchange.reload.status).to eq('failed')
    end

    # The sweep guesses a silence where the gateway knows the request never
    # left: the fact replaces the guess, and its code with it.
    it 'replaces the presumption of the sweep' do
      exchange.expire!

      described_class.find(exchange.id).undelivered!(outage)

      expect(exchange.reload).to have_attributes(
        status: 'failed', edm_error_code: nil, presumed_at: nil,
        error_description: 'La passerelle a renoncé à remettre la requête (EBMS:0005 : Connection refused).',
      )
    end

    it 'says the gateway gave up even where it could not say why' do
      exchange.undelivered!(nil)

      expect(exchange.reload.error_description).to eq('La passerelle a renoncé à remettre la requête.')
    end

    it 'is not requalified by the sweep afterwards' do
      exchange.refused_by_access_point!(refusal)

      described_class.find(exchange.id).expire!

      expect(exchange.reload).to have_attributes(edm_error_code: nil, error_description: start_with("Le point d'accès"))
    end

    it 'is not requalified by the sweep once the gateway has given up' do
      exchange.undelivered!(outage)

      described_class.find(exchange.id).expire!

      expect(exchange.reload).to have_attributes(edm_error_code: nil, presumed_at: nil,
        error_description: start_with('La passerelle a renoncé'))
    end

    it 'overrules no answer' do
      exchange.delivered!

      described_class.find(exchange.id).refused_by_access_point!(refusal)

      expect(exchange.reload.status).to eq('delivered')
    end
  end
end
