require 'rails_helper'

# The demonstration set names constants — procedure codes, conversation statuses
# — from inside a block `Rails.env.development?` guards, so nothing else in this
# suite ever evaluates it: a constant renamed everywhere but here stays green
# through RSpec and fails the end-to-end workflow, the only one that runs
# `db:seed`. This example is what makes that a second rather than four minutes.
RSpec.describe 'db/seeds.rb' do
  it 'replays without raising' do
    expect { replay }.not_to raise_error
  end

  # RG22 of OOTS-356: a publication left unanswered, once, rendered as the channel renders one.
  it 'sows one publication to the directories left unanswered past its deadline' do
    2.times { replay }

    submission = LcmSubmission.sole
    expect(submission).to have_attributes(state: 'pending', responses: [])
    expect(submission.unanswered?(timeout: 60.minutes, now: Time.current)).to be(true)
    expect(Nokogiri::XML(submission.message).root.name).to eq('SubmitObjectsRequest')
  end

  # RG10 of OOTS-252: one connectivity test per settled outcome, once each.
  it 'sows one connectivity test per settled outcome, once' do
    2.times { replay }

    expect(ConnectivityTest.pluck(:outcome))
      .to match_array(ConnectivityTest::OUTCOMES - [ConnectivityTest::PENDING] + [ConnectivityTest::FAILED])
    expect(ConnectivityTest.where(outcome: 'not_submitted').pluck(:message_id)).to eq([nil])
  end

  # CA22 of OOTS-348: the space the entry without ProConnect opens is one the
  # seeds registered, under the agent they name.
  it 'registers the service provider whose space the development entry opens, naming its agent' do
    2.times { replay }

    agent = ProviderAgent.demonstration
    registered = RequesterRegistration.find_sole_by(siret: agent.siret)

    expect(agent.registration).to eq(registered)
    expect(registered.names?(agent.email)).to be(true)
  end

  it 'opens one exchange per status the console can show' do
    replay

    expect(Exchange.distinct.pluck(:status)).to match_array(Exchange::STATUSES)
  end

  # The demonstration is the only data the console is ever read against by hand,
  # so a column it never fills is a page nobody has looked at. Asserted on the
  # two the code fills differently rather than on the whole row: the evidence
  # identifier rides on the document, so an answer that carried one names it and
  # a deferral names nothing.
  it 'names the evidence on the responses that carried one, and on no other event' do
    replay

    named = AuditEvent.where.not(evidence_identifier: nil)

    expect(named.pluck(:event_type).uniq).to match_array(%w[response_sent response_received])
    expect(named.count).to eq(7)
  end

  # RG10: what the journal keeps of a document France served has to be
  # recomputable from the exchange that keeps it — its subject, the instant of
  # the row, the identifier that row gives the evidence. That is the whole of
  # what `journal_des_echanges.md` offers for settling a dispute, the bytes being
  # kept nowhere, and it is walkable here rather than only readable.
  it 'gives a served response the digest of a document the exchange reproduces' do
    replay

    served = AuditEvent.where(event_type: 'response_sent').where.not(evidence_digest: nil)

    expect(served).to be_any
    served.each { |event| expect(event.evidence_digest).to eq(reproduced_digest(event)) }
  end

  # And the counterpart: a document a correspondent issued was produced nowhere
  # here, so no row of an outgoing exchange may carry a digest this application
  # could have computed, nor the one of the sample attachment the reference
  # messages still carry.
  it 'gives a received document a digest that comes from nowhere in this repository' do
    replay

    received = AuditEvent.where(event_type: %w[response_received evidence_delivered])
      .where.not(evidence_digest: nil)

    expect(received).to be_any
    expect(received.pluck(:evidence_digest))
      .not_to include(Digest::SHA256.hexdigest(Rails.root.join('assets/drapeau.pdf').binread))
  end

  # `detail` is filled on the way in as well as on the way out: a response that
  # broke a rule of chapter 4.6 names it there, and the exchange was settled all
  # the same — nothing is refused over one.
  it 'names on an arriving response the rule of chapter 4.6 it broke' do
    replay

    arrived = AuditEvent.where(event_type: 'response_received')
    breaching = arrived.where.not(detail: nil).sole

    expect(arrived.filter_map(&:detail)).to contain_exactly(a_string_starting_with('R-EDM-RESP-C002'))
    expect(Exchange.find_sole_by(exchange_id: breaching.exchange_id))
      .to have_attributes(country_code: 'CZ', status: 'delivered')
  end

  # The correlation of chapter 4.8: a request and the answer to it name one
  # request identifier, which is the whole of what following an exchange means.
  #
  # Presence asserted before equality, and not `compact`ed away: a list holding
  # one identifier and one nil has exactly as many distinct values as a list
  # holding the same identifier twice, so dropping the nils would pass the very
  # regression this guards against.
  it 'gives the events of one exchange the identifiers that tie them together' do
    replay

    answered = AuditEvent.where(event_type: %w[request_received response_sent])
      .where(exchange_id: Exchange.find_sole_by(incoming: true, status: 'delivered', country_code: 'BE').exchange_id)
      .index_by(&:event_type)

    expect(answered.keys).to contain_exactly('request_received', 'response_sent')
    expect(answered.values.map(&:request_id)).to all(be_present)
    expect(answered.values.map(&:request_id).uniq.size).to eq(1)
  end

  # One action per message, and the three the TDD define: asserted on the whole
  # set rather than on a sample, a wrong constant on one line of the table
  # being exactly the kind of fault a sample walks past.
  it 'names every message by the action it carried' do
    replay

    circulated = AuditEvent::SENT_BY_FRANCE + AuditEvent::RECEIVED_BY_FRANCE
    pairs = AuditEvent.where(event_type: circulated).distinct.pluck(:event_type, :ebms_action)

    expect(pairs.size).to eq(circulated.size)
    expect(pairs.to_h).to eq(
      'request_sent' => EbmsAction::EXECUTE_QUERY_REQUEST,
      'request_received' => EbmsAction::EXECUTE_QUERY_REQUEST,
      'response_sent' => EbmsAction::EXECUTE_QUERY_RESPONSE,
      'response_received' => EbmsAction::EXECUTE_QUERY_RESPONSE,
      'error_sent' => EbmsAction::EXCEPTION_RESPONSE,
      'error_received' => EbmsAction::EXCEPTION_RESPONSE,
    )
  end

  # The answer's own identifier, which fewer events carry than the request's,
  # and which the two sides do not spell alike — the demonstration would teach
  # one shape for both if nothing held them apart.
  it 'names the answer only where France or its correspondent built one' do
    replay

    expect(AuditEvent.where.not(response_id: nil).distinct.pluck(:event_type))
      .to contain_exactly('response_sent', 'response_received', 'error_sent', 'answer_not_sent',
        'answer_outcome_unknown')

    expect(AuditEvent.where.not(request_id: nil).pluck(:request_id)).to all(start_with('urn:uuid:'))
    expect(AuditEvent.where.not(response_id: nil).pluck(:response_id)).to all(match(/\A\h{8}-(\h{4}-){3}\h{12}\z/))
  end

  # The answer the gateway would not take names the request it answered, read
  # back from the arrival rather than drawn again: a `find_by` that missed would
  # leave the one line holding that answer correlated to nothing.
  it 'ties the answer the gateway refused to the request it was answering' do
    replay

    unsent = AuditEvent.find_sole_by(event_type: 'answer_not_sent')
    arrived = AuditEvent.find_sole_by(exchange_id: unsent.exchange_id, event_type: 'request_received')

    expect(unsent.request_id).to be_present
    expect(unsent.request_id).to eq(arrived.request_id)
    expect(unsent.response_id).to be_present
  end

  # OOTS-390, CA10: the line the code writes for a refusal whose taking is
  # unknown, and nothing it does not write.
  it 'keeps a refusal whose taking by the gateway is unknown, under the request it answers' do
    replay

    unknown = AuditEvent.find_sole_by(event_type: 'answer_outcome_unknown')
    arrived = AuditEvent.find_sole_by(exchange_id: unknown.exchange_id, event_type: 'request_received')

    expect(unknown).to have_attributes(
      ebms_action: EbmsAction::EXCEPTION_RESPONSE, edm_error_code: 'EDM:ERR:0004',
      request_id: arrived.request_id, message_id: nil, evidence_digest: nil,
      regrep_body: include('EDM:ERR:0004'), ebms_header: be_present,
    )
    expect(Exchange.find_sole_by(exchange_id: unknown.exchange_id)).to have_attributes(status: 'failed', edm_error_code: nil)
  end

  # Chapter 4.5.1 lets the evidence subject be an organisation, which has
  # neither a given name nor a date of birth: the demonstration carries one, so
  # that the second form of the subject search is read at least once against a
  # line it answers.
  it 'records an organisation as an evidence subject, under its own form of key' do
    replay

    about_an_organisation = AuditEvent.about_subject(
      AuditEvent.legal_subject_key(eidas_identifier: 'FR/DE/A2635542Y'),
    )

    expect(about_an_organisation.sole.evidence_subject).to include('legal_name')
  end

  # Chapter 4.6 leaves nobody the duty to refuse a subject a correspondent
  # answered short of a field, so the journal records one that composes neither
  # form of key: the demonstration carries it, so that the detail page is read
  # at least once against a line whose subject search is legitimately absent.
  it 'records a confirmed subject short of a field, and gives it no key at all' do
    replay

    keyless = AuditEvent.where(evidence_subject_key: nil).where.not(evidence_subject: nil).sole

    expect(keyless).to have_attributes(event_type: 'response_received')
    expect(keyless.described_subject.keys).not_to include('date_of_birth')
  end

  # Chapter 4.5.2 has the provider confirm the identity it matched, so one
  # exchange carries two subjects: the one the request asked about, and the one
  # the response came back with. The demonstration makes them differ the way the
  # chapter describes — the provider completes rather than contradicts — so that
  # the console is read at least once against the gap an auditor came for.
  #
  # Thinner in one direction all the same: `R-EDM-RESP-S041` closes a response
  # on five elements, so the level of assurance and the sex that a request may
  # carry have no place in what comes back, and `EvidenceResponseParser` reads
  # neither. A demonstration echoing them would show an auditor a confirmation
  # no correspondent is able to send.
  it 'gives one exchange the subject its request asked for and the one its response confirmed' do
    replay

    delivered = Exchange.find_sole_by(incoming: false, status: 'delivered', country_code: 'FI',
      exchange_id: AuditEvent.where(event_type: 'evidence_delivered').select(:exchange_id))
    asked, confirmed = AuditEvent.where(exchange_id: delivered.exchange_id,
      event_type: %w[request_sent response_received]).order(:id).map(&:described_subject)

    expect(asked.keys).to include('level_of_assurance', 'gender')
    expect(confirmed)
      .to eq(asked.except('level_of_assurance', 'gender').merge('eidas_identifier' => 'FR/FI/123123123'))
  end

  # One subject carries the two optional attributes and one carries neither, so
  # that the console shows both states: chapter 2.1 leaves the sex and the place
  # of birth optional, and a correspondent sending neither is the ordinary case.
  # Filled everywhere, the column would read as owed.
  it 'gives one exchange a subject carrying neither optional attribute' do
    replay

    minimal = Exchange.find_sole_by(incoming: true, country_code: 'BE')
    described = AuditEvent.find_sole_by(exchange_id: minimal.exchange_id, event_type: 'request_received')
      .described_subject

    expect(described.keys).to include('level_of_assurance')
    expect(described.keys).not_to include('place_of_birth', 'gender')
  end

  # And nowhere else on the way back, because `AuditTrail` writes it nowhere
  # else: a deferral announces no metadata, so it carries no subject, and the
  # answer France sends carries none either — the subject it read of the request
  # already has its own line on the same exchange.
  it 'names no subject on an answer that carried no metadata, nor on one France sent' do
    replay

    carrying = AuditEvent.where(event_type: %w[response_received response_sent])
      .reject { |one| one.evidence_subject.nil? }

    expect(carrying.map { |one| [one.event_type, one.exchange.status] })
      .to match_array(Array.new(4) { %w[response_received delivered] })
  end

  # The evidence type the demonstration gives a served document, no column of the
  # journal carrying one. Spelt out again here rather than read from the seed,
  # which composes it inside the block `Rails.env.development?` guards: a change
  # on one side has to fail on the other.
  DEMONSTRATION_EVIDENCE_TYPE = EvidenceType.new(
    id: 'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/6f9619ff-8b86-d011-b42d-00c04fc964ff',
    descriptions: { 'FR' => "Attestation d'inscription", 'EN' => 'Certificate of enrolment' },
    distribution_formats: [EvidenceType::PDF],
  ).freeze

  # OOTS-291 CA10: the student status, served in JSON.
  it 'shows an incoming exchange served in JSON' do
    replay

    expect(AuditEvent.where(event_type: 'response_sent', evidence_mime_type: StudentStatus::DATA.format)).to be_any
  end

  # The document that row says France served, produced again from what the
  # exchange holds: France keeps no bytes, so this is the only way back to them.
  def reproduced_digest(event)
    return Digest::SHA256.hexdigest(student_status_of(requested_subject(event))) if
      event.evidence_mime_type == StudentStatus::DATA.format

    Digest::SHA256.hexdigest(
      EvidenceDocumentBuilder.new(
        evidence_id: event.evidence_identifier, instant: event.occurred_at,
        evidence_type: DEMONSTRATION_EVIDENCE_TYPE, beneficiary: requested_subject(event),
      ).render,
    )
  end

  # The object `data` the seed gives API Particulier's answer for the subject.
  def student_status_of(subject)
    JSON.generate(
      'identite' => { 'nom_naissance' => subject.family_name, 'prenom' => subject.given_name,
                      'date_naissance' => subject.date_of_birth },
      'admissions' => [{ 'date_debut' => '2026-09-01', 'date_fin' => '2027-08-31', 'est_inscrit' => true,
                         'regime_formation' => { 'libelle' => 'formation initiale', 'code' => 'RF1' },
                         'code_cog_insee_commune' => '44109',
                         'etablissement_etudes' => { 'uai' => '0440984F', 'nom' => 'Nantes Université' } }],
    )
  end

  # The subject of the exchange, which the request names and the French answer
  # does not: `AuditTrail#response_sent` writes none, the row of the arriving
  # request carrying it already.
  def requested_subject(event)
    described = JSON.parse(AuditEvent.find_sole_by(exchange_id: event.exchange_id,
      event_type: 'request_received').evidence_subject).symbolize_keys

    described.key?(:legal_name) ? LegalPerson.new(described) : NaturalPerson.new(described)
  end

  # The seed narrates what it wrote, which the suite has no use for.
  def replay
    allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new('development'))
    spoken = $stdout
    $stdout = StringIO.new

    load Rails.root.join('db/seeds.rb')
  ensure
    $stdout = spoken
  end

  # RG32 of OOTS-72: an exchange that went through France's preview space,
  # with the events article 17(2) and chapter 4.8 §3.2 ask for.
  it 'shows an exchange through the preview space, with its address, visit and decision' do
    replay

    previewed = Exchange.find_sole_by(incoming: true, country_code: 'SE')
    events = AuditEvent.where(exchange_id: previewed.exchange_id).order(:occurred_at)

    expect(events.pluck(:event_type))
      .to eq(%w[request_received error_sent preview_visited preview_identified preview_visited preview_decided response_sent])
    expect(events.find_sole_by(event_type: 'preview_identified').detail).to eq(PreviewSession::CONFIRMED)
    expect(events.find_sole_by(event_type: 'error_sent').preview_location).to eq(previewed.preview_location)
    expect(events.find_sole_by(event_type: 'preview_decided').detail).to eq(PreviewSession::ACCEPTED)
  end

  # CA7 of OOTS-306: no document matched the user, which the journal says of
  # how the preview ended, and the answer carried none.
  it 'shows an exchange through the preview space where no document matched' do
    replay

    unmatched = Exchange.find_sole_by(incoming: true, country_code: 'MT')
    events = AuditEvent.where(exchange_id: unmatched.exchange_id).order(:occurred_at)

    expect(unmatched.status).to eq('unmatched')
    expect(events.pluck(:event_type))
      .to eq(%w[request_received error_sent preview_visited preview_identified preview_visited preview_decided
                response_sent])
    expect(events.find_sole_by(event_type: 'preview_decided').detail).to eq(PreviewSession::UNMATCHED)
    expect(events.find_sole_by(event_type: 'response_sent'))
      .to have_attributes(evidence_digest: nil, evidence_identifier: nil, evidence_content_id: nil)
  end

  it 'delivers no incoming exchange France answered with nothing' do
    replay

    answered_empty = AuditEvent.where(event_type: 'response_sent', evidence_identifier: nil).select(:exchange_id)
    expect(Exchange.where(incoming: true, exchange_id: answered_empty, status: 'delivered')).to be_none
  end

  # CA19 of OOTS-67: the two ends a preview France asked for can reach, each
  # with the second request, the return and — for the one delivered — the
  # evidence handed over.
  it 'shows exchanges through a correspondent\'s preview, delivered and declined' do
    replay

    delivered = Exchange.find_sole_by(incoming: false, country_code: 'EE')
    declined = Exchange.find_sole_by(incoming: false, country_code: 'LV')
    events = AuditEvent.where(exchange_id: delivered.exchange_id).order(:occurred_at)

    expect(events.pluck(:event_type))
      .to eq(%w[request_sent error_received request_sent return_to_procedure response_received evidence_delivered])
    expect(events.where(event_type: 'request_sent').last.preview_location).to eq(delivered.preview_location)
    expect(events.find_sole_by(event_type: 'return_to_procedure').preview_location)
      .to eq(PublicAddress.preview_return(delivered.return_token))
    expect(events.find_sole_by(event_type: 'response_received').request_id).to eq(delivered.request_id)
    expect(declined).to have_attributes(status: 'declined', preview_confirmed_at: be_present)
    expect(AuditEvent.where(exchange_id: declined.exchange_id, event_type: 'evidence_delivered')).to be_none
  end

  # RG7 of OOTS-241: the first response said no evidence matches, and the
  # journal names neither evidence nor subject for it.
  it 'shows an exchange no evidence matched, with its request and its response alone' do
    replay

    unmatched = Exchange.find_sole_by(incoming: false, status: 'unmatched')
    events = AuditEvent.where(exchange_id: unmatched.exchange_id).order(:occurred_at)

    expect(unmatched).to have_attributes(incoming: false, edm_error_code: nil, preview_confirmed_at: nil)
    expect(events.pluck(:event_type)).to eq(%w[request_sent response_received])
    expect(events.find_sole_by(event_type: 'response_received'))
      .to have_attributes(evidence_identifier: nil, evidence_digest: nil, evidence_subject: nil)
  end

  it 'writes the second request once, however many times it is replayed' do
    2.times { replay }

    expect(AuditEvent.where(exchange_id: Exchange.find_sole_by(country_code: 'EE').exchange_id,
      event_type: 'request_sent').count).to eq(2)
  end
end
