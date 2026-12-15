require 'rails_helper'

# The exchange log of chapter 4.8, exercised on the envelopes a real Domibus
# produced: what it records has to survive whatever a correspondent sends, and
# `incoming/reel/` is the only corpus that proves that.
RSpec.describe AuditTrail do
  subject(:audit_trail) { described_class.new }

  def journalled = AuditEvent.order(:id).last

  describe 'a request another member state addressed to France' do
    let(:message) { RetrievedMessageParser.new(real_envelope('requete')) }

    before { audit_trail.message_received(message:, message_id: 'message-passerelle') }

    it 'records what ties the exchange together' do
      expect(journalled).to have_attributes(
        event_type: 'request_received',
        ebms_action: EbmsAction::EXECUTE_QUERY_REQUEST,
        conversation_id: '1589c463-ccb7-4c0e-8044-c7198d844c16',
        exchange_id: '1647038b-7eaf-4711-b738-d5d83f96fa7b',
        message_id: 'message-passerelle',
        request_id: 'urn:uuid:cdd87e02-2bdc-4ce6-bdc9-79e05adae700',
      )
    end

    # « Party identifier for requesting authority », with its scheme: a bare
    # SIRET designates nobody outside France.
    it 'records both corners with their identifier scheme' do
      expect(journalled).to have_attributes(
        requesting_authority_id: '00000000000002',
        requesting_authority_scheme: 'urn:cef.eu:names:identifier:EAS:0009',
        providing_authority_id: Settings.french_provider_identity[:id],
        country_code: 'FR',
      )
    end

    it 'records the subject of the evidence, and the key it is looked up by' do
      expect(journalled.evidence_subject).to include('Dupont', 'Sophie', '1965-11-25')
      expect(journalled.evidence_subject_key).to eq('dupont|sophie|1965-11-25')
    end

    # `R-EDM-REQ-C043` judges the date on `normalize-space(text())`, so one
    # padded with blanks is conformant — and what the journal keeps of it is the
    # canonical form, out of which the key composes itself.
    it 'records the normalised date of birth of a subject that arrived padded' do
      padded = envelope_with_body('requete') do |body|
        body.sub(%r{<sdg:DateOfBirth>.*?</sdg:DateOfBirth>}m, "<sdg:DateOfBirth>\n  1978-09-09\n</sdg:DateOfBirth>")
      end
      audit_trail.message_received(message: padded, message_id: 'un-autre')

      expect(journalled.described_subject['date_of_birth']).to eq('1978-09-09')
      expect(journalled.evidence_subject_key).to eq('dupont|sophie|1978-09-09')
    end

    # `R-EDM-REQ-C040` carries the `i` flag: the case that arrived is the case
    # that conforms, and the journal records the subject as it circulated.
    # Both forms, because a reader that folded either way would still pass one.
    %w[es/at/02635542Y ES/AT/02635542Y].each do |identifier|
      it "records the eIDAS identifier #{identifier} just as it arrived" do
        identified = envelope_with_body('requete') do |body|
          body.sub('<sdg:FamilyName>',
            %(<sdg:Identifier schemeID="eidas">#{identifier}</sdg:Identifier><sdg:FamilyName>))
        end
        audit_trail.message_received(message: identified, message_id: 'un-autre')

        expect(journalled.described_subject['eidas_identifier']).to eq(identifier)
      end
    end

    # Two member states spell a name in two cases and mean one person; the key
    # is what an auditor asks « what circulated about this person » with.
    it 'folds the case, so one person yields one key' do
      shouting = envelope_with_body('requete') { |body| body.sub('Dupont', 'DUPONT') }
      audit_trail.message_received(message: shouting, message_id: 'un-autre')

      expect(journalled.evidence_subject_key).to eq('dupont|sophie|1965-11-25')
    end

    # Chapter 4.5.1 lets the evidence subject be an organisation, and chapter
    # 4.8 asks for the subject either way. Before the reading existed, the key
    # composed itself out of fields an organisation has none of and raised an
    # `ArgumentError` — which `readable` does not catch, so the whole line was
    # lost with it.
    describe 'when the subject is a legal person' do
      before do
        AuditEvent.delete_all
        audit_trail.message_received(message: envelope_about_an_organisation, message_id: 'message-passerelle')
      end

      it 'records the organisation, with the identifiers it declared' do
        expect(journalled.described_subject).to eq(
          'eidas_identifier' => 'FR/DE/A2635542Y',
          'legal_name' => 'Établissements Dupont & Fils',
          'identifiers' => { 'VAT' => 'FR12345678901', 'LEI' => '969500HBOM1RJXTLZ57' },
        )
      end

      it 'records the key of its eIDAS identifier, which is what searches find it by' do
        expect(journalled.evidence_subject_key).to eq('legal|fr/de/a2635542y')
      end

      it 'records the rest of the request all the same' do
        expect(journalled).to have_attributes(event_type: 'request_received', procedure_code: '00')
      end
    end

    it 'records the business context' do
      expect(journalled).to have_attributes(procedure_code: '00', evidence_type_id: end_with('00000000-0000-0000-0000-000000000000'))
    end

    # Chapter 4.8, in both its tables: « MIME type and full content of first
    # MIME part ». Byte for byte and not `include`: what is kept is what
    # circulated, and Domibus erased it as it handed it over.
    it 'keeps the first MIME part whole, under the type the correspondent declared' do
      expect(journalled).to have_attributes(
        regrep_mime_type: 'application/x-ebrs+xml',
        regrep_body: message.first_part.content,
      )
      expect(journalled.regrep_body).to start_with('<?xml').and include('QueryRequest')
    end

    it 'keeps the ebMS header whole beside it' do
      expect(journalled.ebms_header).to eq(message.ebms_header)
    end
  end

  describe 'an answer carrying evidence' do
    let(:message) { RetrievedMessageParser.new(real_envelope('reponseAvecPieceJointe')) }

    before { audit_trail.message_received(message:, message_id: 'message-passerelle') }

    # The digest is of the evidence as this application holds it: what it proves
    # is that a document produced later is the one that went through. The route
    # to the signature Domibus put on the transmitted part is `message_id`,
    # which chapter 4.8 traces.
    it 'records the fingerprint of the evidence, and never the evidence' do
      expect(journalled).to have_attributes(
        event_type: 'response_received',
        evidence_digest: Digest::SHA256.hexdigest(message.evidence(EvidenceType::PDF).content),
        evidence_mime_type: 'application/pdf',
        country_code: 'FR',
      )
    end

    # « For evidence content referenced using `rim:RepositoryItemRef` elements,
    # MIME type and MIME content identifier », which chapter 4.8 stars for the
    # requester, the access points and the data service alike. The identifier is
    # what ties the attachment to the reference the body makes of it — the same
    # `cid:` on both sides — and, through `message_id`, to the part the gateway
    # signed.
    it 'records the reference the response made of the attachment' do
      expect(journalled.evidence_content_id)
        .to eq('cid:802edbd4-fdfb-4345-84bd-0b7f17549075@pdf.oots.fr')
        .and eq(Nokogiri::XML(journalled.regrep_body)
          .at_xpath('//rim:RepositoryItemRef/@xlink:href', OotsNamespaces::NAMESPACES).value)
    end

    # Chapter 4.8 asks the response flow for both parties, the response
    # identifier and the evidence identifier. The correlation identifiers come
    # from the header either way, so what is missing here is detail rather than
    # trace — but it is the detail an auditor reconciles a document by.
    it 'records the identifiers chapter 4.8 asks the response flow for' do
      expect(journalled).to have_attributes(
        request_id: message.body.request_id,
        response_id: message.body.response_id,
        evidence_identifier: message.body.evidence_identifier,
      )
    end

    it 'leaves the detail empty for a response that breaks no rule' do
      expect(journalled.detail).to be_nil
    end

    # Chapter 4.6 assigns the duty of validating to nobody and no error path runs
    # from a portal back to a provider, so the response is handled exactly as a
    # conformant one would be: this line is the only place the breach is ever
    # read.
    # The captured response, consistent with itself, against an exchange opened
    # on the earlier line: what `R-EDM-RESP-C002` judges is the response against
    # the request it settles, where chapter 4.7 §2.6.2 judges the response
    # against itself. Two constats, and here only this one.
    it 'names in the detail the rules of chapter 4.6 the response broke' do
      audit_trail.message_received(message:, message_id: 'une-autre', exchange: create(:exchange, :legacy_line))

      expect(journalled).to have_attributes(
        event_type: 'response_received',
        detail: 'R-EDM-RESP-C002 : La réponse reçue annonce oots-edm:v2.0, et non oots-edm:v1.2.',
      )
    end

    # Chapter 4.7 §2.6.2 has such a message « considered invalid », and neither
    # names a subject for the error it asks for nor says what invalid entails —
    # so the line is written and nothing is refused. Named under the chapter,
    # no published assertion crossing the header and the body.
    #
    # `R-EDM-RESP-C002` is silent here on purpose, and that silence is the whole
    # point of the ticket: the slot says what the exchange says, so the only
    # thing out of step is the header, and before this the drift showed up
    # nowhere under its own name.
    it 'names the inconsistency of chapter 4.7 §2.6.2, with both values, and no rule of chapter 4.6' do
      audit_trail.message_received(message: inconsistent_response, message_id: 'une-autre',
        exchange: create(:exchange, :legacy_line))

      expect(journalled.detail).to include('TDD 4.7 §2.6.2', 'oots-edm:v2.0', 'oots-edm:v1.2')
      expect(journalled.detail).not_to include('R-EDM-RESP-C002')
    end

    # The order `broken_rules` composes in, which nothing else pins: the
    # inconsistency says the message is invalid whole, so it precedes the rules
    # of chapter 4.6 it explains. Inverted, no other example would redden.
    it 'puts the inconsistency before the rule of chapter 4.6 it explains' do
      both = envelope_with_body('reponseAvecPieceJointe') do |body|
        body.sub(EdmSpecification::V2_0.identifier, EdmSpecification::V1_2.identifier)
          .sub(%r{<rim:Slot name="IssueDateTime">.*?</rim:Slot>}m, '')
      end

      audit_trail.message_received(message: both, message_id: 'une-autre',
        exchange: create(:exchange, :legacy_line))

      expect(journalled.detail).to start_with('TDD 4.7 §2.6.2').and include('R-EDM-RESP-S011')
    end

    # An absent slot expresses no identifier, so it is no inconsistency: its own
    # rule is what counts it, and naming the chapter beside it would report one
    # drift twice.
    it 'names the rule counting an absent slot, and no inconsistency' do
      without_slot = envelope_without_specification_slot('reponseAvecPieceJointe')

      audit_trail.message_received(message: without_slot, message_id: 'une-autre')

      expect(journalled.detail).to include('R-EDM-RESP-S009')
      expect(journalled.detail).not_to include('TDD 4.7')
    end

    def inconsistent_response = envelope_announcing_two_specifications('reponseAvecPieceJointe')

    # Every one, not the first: the journal keeps one row per arrival, so a
    # composition stopping at one violation would hide the rest for good.
    # Its version announcements are left agreeing with each other, as the spec
    # above needs them to: the rule of chapter 4.6 comes from the slot being out
    # of step with the *exchange*, which is what that rule judges.
    it 'names every rule the response broke, and not only the first' do
      broken = envelope_with_body('reponseAvecPieceJointe') do |body|
        body.sub(%r{<rim:Slot name="IssueDateTime">.*?</rim:Slot>}m, '')
      end

      audit_trail.message_received(message: broken, message_id: 'une-autre',
        exchange: create(:exchange, :legacy_line))

      expect(journalled.detail).to include('R-EDM-RESP-C002', 'R-EDM-RESP-S011')
      expect(journalled.detail).not_to include('TDD 4.7')
    end

    # The chain chapter 4.8 describes, as far as the journal takes it: from the
    # identifier the provider gave the document, one row yields the eDelivery
    # message identifier and the reference of the part inside it — which is
    # where the gateway's signed metadata are read from.
    it 'lets the non-repudiation chain be walked from the evidence identifier' do
      entry = AuditEvent.find_by(evidence_identifier: message.body.evidence_identifier)

      expect(entry).to have_attributes(
        message_id: 'message-passerelle',
        evidence_content_id: 'cid:802edbd4-fdfb-4345-84bd-0b7f17549075@pdf.oots.fr',
      )
    end

    it 'records both parties of the exchange' do
      expect(journalled).to have_attributes(
        requesting_authority_id: message.body.requester.ebms_identity.id,
        requesting_authority_scheme: message.body.requester.ebms_identity.type_id,
        providing_authority_id: message.body.provider.ebms_identity.id,
        providing_authority_scheme: message.body.provider.ebms_identity.type_id,
      )
    end

    # The subject the provider says it matched — chapter 4.5.2 has `sdg:IsAbout`
    # confirm the identity matching — which the sentence opening §3.2 of chapter
    # 4.8 has a requester log: « the information included in the evidence
    # response, with the exception of the evidence itself, must be logged ».
    it 'records the subject the provider confirms having matched' do
      expect(journalled.evidence_subject).to include('Dupont', 'Sophie', '1965-11-25')
      expect(journalled.evidence_subject_key).to eq('dupont|sophie|1965-11-25')
    end

    # The chapter asks for the *first* part. The evidence travels in a second
    # one, and it is the fingerprint that stands for it — the journal is not
    # where a PDF is kept.
    it 'keeps the metadata document and never the evidence beside it' do
      expect(journalled.regrep_body).to eq(message.first_part.content)
      expect(journalled.regrep_body).to include('QueryResponse')
      expect(journalled.regrep_body).not_to include('%PDF')
    end
  end

  # The two subjects of one exchange, which chapter 4.5.2 allows to differ: the
  # request holds whom the evidence was asked about, the response whom the
  # provider says it matched. The journal keeps both rather than reconciling
  # them — the gap is the thing an auditor came for.
  describe 'an answer naming a subject the request did not' do
    let(:asked) { RetrievedMessageParser.new(real_envelope('requete')) }

    # The captured request and the captured response belong to one exchange, and
    # name the same person: the divergence has to be put there.
    let(:matched) do
      envelope_with_body('reponseAvecPieceJointe') do |body|
        body.sub('<sdg:GivenName>Sophie</sdg:GivenName>', '<sdg:GivenName>Sofia</sdg:GivenName>')
      end
    end

    before do
      audit_trail.message_received(message: asked, message_id: 'la-requete')
      audit_trail.message_received(message: matched, message_id: 'la-reponse')
    end

    it 'leaves the two readable side by side, under the one exchange' do
      asked_for, confirmed = AuditEvent.where(exchange_id: asked.exchange_id).order(:id).map(&:evidence_subject)

      expect(asked_for).to include('Sophie')
      expect(confirmed).to include('Sofia')
    end

    # Both keys are composed the same way, so the search of the console answers
    # for each subject on its own — which is what makes the gap findable rather
    # than merely stored.
    it 'gives each of them the key it is looked up by' do
      expect(AuditEvent.about_subject('dupont|sofia|1965-11-25').pick(:event_type)).to eq('response_received')
      expect(AuditEvent.about_subject('dupont|sophie|1965-11-25').pick(:event_type)).to eq('request_received')
    end
  end

  # Chapter 4.5.1 lets the evidence subject be an organisation, and
  # `R-EDM-RESP-S042` carries that over to the response — the identifier and the
  # name alone, the sectoral identifiers excluded. Both ends of an exchange
  # therefore key on what the response also carries.
  describe 'an answer about an organisation' do
    let(:message) { response_about_an_organisation }

    before { audit_trail.message_received(message:, message_id: 'message-passerelle') }

    it 'records it whole, under the key an auditor searches it by' do
      expect(journalled.described_subject)
        .to eq('eidas_identifier' => 'FR/DE/A2635542Y', 'legal_name' => 'Établissements Dupont & Fils')
      expect(journalled.evidence_subject_key).to eq('legal|fr/de/a2635542y')
    end
  end

  # The consequence of reading without validating, and the one worth knowing: a
  # subject a provider cut short carries neither form of key whole, so it is
  # recorded entire and loses its key silently — the search by subject no longer
  # finds it. Accepted rather than refused: the
  # exchange would otherwise die over a column only the journal reads.
  describe 'an answer naming a subject short of a field' do
    let(:message) do
      envelope_with_body('reponseAvecPieceJointe') { |body| body.sub(%r{<sdg:GivenName>.*?</sdg:GivenName>}, '') }
    end

    before { audit_trail.message_received(message:, message_id: 'message-passerelle') }

    it 'records what was read, and no key to search it by' do
      expect(journalled.described_subject).to eq('family_name' => 'Dupont', 'date_of_birth' => '1965-11-25')
      expect(journalled.evidence_subject_key).to be_nil
    end
  end

  describe 'a message naming a subject too long to index' do
    let(:family_name) { unindexable_name }

    def named_at_length(fixture)
      envelope_with_body(fixture) do |body|
        body.sub(%r{<sdg:FamilyName>.*?</sdg:FamilyName>}, "<sdg:FamilyName>#{family_name}</sdg:FamilyName>")
      end
    end

    it 'records the request received, with its whole subject and no key' do
      audit_trail.message_received(message: named_at_length('requete'), message_id: 'la-requete')

      expect(journalled).to have_attributes(event_type: 'request_received', evidence_subject_key: nil)
      expect(journalled.described_subject['family_name']).to eq(family_name)
    end

    it 'records the response received, with its whole subject and no key' do
      audit_trail.message_received(message: named_at_length('reponseAvecPieceJointe'), message_id: 'la-reponse')

      expect(journalled).to have_attributes(event_type: 'response_received', evidence_subject_key: nil)
      expect(journalled.described_subject['family_name']).to eq(family_name)
    end
  end

  # `R-EDM-RESP-S004` and `R-EDM-ERR-S004` want a UUID, but the journal records
  # what arrived without validating it, and chapter 4.8 asks for the
  # `requestId` of an answer: the line must be written, the identifier whole.
  describe 'an answer naming a requestId too long to index' do
    let(:request_id) { unindexable_name }

    def answering_at_length(fixture)
      envelope_with_body(fixture) { |body| body.sub(/requestId="[^"]*"/, %(requestId="#{request_id}")) }
    end

    it 'records the response received, with its whole requestId' do
      audit_trail.message_received(message: answering_at_length('reponseAvecPieceJointe'), message_id: 'la-reponse')

      expect(journalled).to have_attributes(event_type: 'response_received', request_id:)
    end

    it 'records the error response received, with its whole requestId' do
      audit_trail.message_received(message: answering_at_length('erreurObjetIntrouvable'), message_id: 'l-erreur')

      expect(journalled).to have_attributes(event_type: 'error_received', request_id:)
    end

    # The index keeps the lines of received requests, and `R-EDM-REQ-S004`
    # makes the parser refuse any identifier but a UUID: no correspondent can
    # put an unindexable value in the column through a request.
    it 'records a request under an identifier of that length with no request_id' do
      long = envelope_with_body('requete') { |body| body.sub(/id="urn:uuid:[^"]*"/, %(id="#{request_id}")) }

      audit_trail.message_received(message: long, message_id: 'la-requete')

      expect(journalled).to have_attributes(event_type: 'request_received', request_id: nil)
      expect(journalled.regrep_body).to include(request_id)
    end
  end

  # `R-EDM-RESP-S062` requires the element of whoever writes a response, and
  # nothing refuses one that omits it: no error path runs from a portal back to
  # a provider, so the absence is recorded and the exchange goes on.
  describe 'an answer that names no subject' do
    let(:message) do
      envelope_with_body('reponseAvecPieceJointe') { |body| body.sub(%r{<sdg:IsAbout>.*?</sdg:IsAbout>}m, '') }
    end

    it 'writes the line with both columns empty, and warns of no unreadable field' do
      allow(Rails.logger).to receive(:warn)

      audit_trail.message_received(message:, message_id: 'message-passerelle')

      expect(Rails.logger).not_to have_received(:warn)
      expect(journalled).to have_attributes(
        event_type: 'response_received', evidence_subject: nil, evidence_subject_key: nil,
      )
    end
  end

  # A deferral is journalled like any other response received: the body carries
  # neither evidence metadata nor a PDF payload, and `readable` is what keeps
  # both absences from costing the line itself.
  describe 'an answer announcing the evidence for later' do
    let(:message) { RetrievedMessageParser.new(built_envelope('reponseDifferee')) }

    before { audit_trail.message_received(message:, message_id: 'message-passerelle') }

    it 'records the arrival, with no fingerprint to record' do
      expect(journalled).to have_attributes(
        event_type: 'response_received',
        evidence_digest: nil,
        evidence_mime_type: nil,
        evidence_content_id: nil,
      )
    end

    # And no subject either: the subject travels in the evidence metadata, which
    # an announcement carries none of. What was asked for stays on the request's
    # own line, where it was written.
    it 'records no subject, the announcement describing no evidence' do
      expect(journalled).to have_attributes(evidence_subject: nil, evidence_subject_key: nil)
    end

    it 'still records what correlates the answer to its request' do
      expect(journalled).to have_attributes(
        conversation_id: message.conversation_id,
        request_id: message.body.request_id,
        response_id: message.body.response_id,
      )
    end

    it 'keeps the announcement itself' do
      expect(journalled.regrep_body).to eq(message.first_part.content)
    end

    # Chapter 4.5.2 lets this answer carry no document, so looking for one and
    # failing is not news. An application log that says « unreadable field » on
    # the ordinary case is worth nothing on the malformed one.
    it 'reports no unreadable field for the document it never claimed to carry' do
      allow(Rails.logger).to receive(:warn)

      audit_trail.message_received(message:, message_id: 'message-passerelle')

      expect(Rails.logger).not_to have_received(:warn)
    end
  end

  # The half of the guard that gives the silence above its worth: a part was
  # announced and could not be read, which is the one case left that warns.
  describe 'an answer announcing evidence its envelope does not carry' do
    let(:message) { RetrievedMessageParser.new(envelope_without_evidence_payload) }

    it 'names the field it could not read, and writes the line without it' do
      allow(Rails.logger).to receive(:warn)

      audit_trail.message_received(message:, message_id: 'message-passerelle')

      expect(Rails.logger).to have_received(:warn).with(/evidence/)
      expect(journalled).to have_attributes(
        event_type: 'response_received',
        evidence_digest: nil, evidence_mime_type: nil, evidence_content_id: nil,
      )
    end
  end

  # The fingerprint is read from the header and the payload, never from the
  # RegRep document — so a body Nokogiri refuses does not take with it the one
  # thing chapter 4.8 keeps to prove which document went through. Reading the
  # status instead of the header would have coupled the two.
  describe 'an answer whose body cannot be read, beside evidence that can' do
    let(:message) { RetrievedMessageParser.new(envelope_with_unreadable_body) }

    it 'still fingerprints the evidence the envelope did carry' do
      audit_trail.message_received(message:, message_id: 'message-passerelle')

      expect(journalled).to have_attributes(
        event_type: 'response_received',
        evidence_digest: Digest::SHA256.hexdigest(message.evidence(EvidenceType::PDF).content),
        evidence_mime_type: 'application/pdf',
        evidence_content_id: 'cid:802edbd4-fdfb-4345-84bd-0b7f17549075@pdf.oots.fr',
        request_id: nil,
        detail: nil,
      )
    end
  end

  describe 'an answer that refuses' do
    let(:message) { RetrievedMessageParser.new(real_envelope('erreurObjetIntrouvable')) }

    before { audit_trail.message_received(message:, message_id: 'message-passerelle') }

    it 'records the code and the reason the correspondent gave' do
      expect(journalled).to have_attributes(
        event_type: 'error_received',
        edm_error_code: 'EDM:ERR:0004',
        detail: 'Object not found',
        country_code: 'FR',
      )
    end

    it 'keeps the rs:Exception as it arrived' do
      expect(journalled.regrep_body).to eq(message.first_part.content)
      expect(journalled.regrep_body).to include('rs:Exception', 'EDM:ERR:0004')
    end

    # A refusal that names nowhere leaves the column empty, rather than a value
    # the message never carried — and says nothing to the application log about
    # it: `R-EDM-ERR-C022` puts the slot on one severity only, so its absence
    # here is the ordinary case. Warning on it would drown the warnings that
    # mean a correspondent really did send something unreadable.
    it 'names no preview location, the refusal carrying none, and says nothing of it' do
      expect(journalled.preview_location).to be_nil
    end

    it 'reports no unreadable field on a refusal that is perfectly readable' do
      allow(Rails.logger).to receive(:warn)

      audit_trail.message_received(message:, message_id: 'message-passerelle')

      expect(Rails.logger).not_to have_received(:warn)
    end

    # The captured refusal is conformant, so the column holds the message alone
    # — which is what proves the rules are named when there are some.
    it 'names no rule of a refusal that breaks none' do
      expect(journalled.detail).to eq('Object not found')
    end

    # `detail` takes both, the table of chapter 4.8 leaving one column for
    # either: what the correspondent said, and the rules of chapter 4.6 it broke
    # saying it.
    it 'records the rules the refusal breaks beside the message it carries' do
      audit_trail.message_received(message: doubled_specification, message_id: 'message-passerelle')

      expect(journalled.detail).to start_with('Object not found').and include('R-EDM-ERR-S009')
    end

    # A refusal announces its version twice like any other message, so the
    # inconsistency of chapter 4.7 §2.6.2 is reported here too — beside the
    # message, and beside the code the exchange is then settled in failure on:
    # the chapter says the message is invalid, and nothing in this repository
    # turns a refusal away for it.
    it 'records the inconsistency of the two announcements beside the code and the message' do
      audit_trail.message_received(message: inconsistent_refusal, message_id: 'message-passerelle',
        exchange: create(:exchange, :legacy_line))

      expect(journalled).to have_attributes(event_type: 'error_received', edm_error_code: 'EDM:ERR:0004')
      expect(journalled.detail)
        .to start_with('Object not found').and include('TDD 4.7 §2.6.2', 'oots-edm:v2.0', 'oots-edm:v1.2')
    end

    def inconsistent_refusal = envelope_announcing_two_specifications('erreurObjetIntrouvable')

    # A report nothing can be made of is journalled all the same, and with the
    # rule that says why: `IncomingMessage::Process` records the arrival before
    # it dispatches it, and the reading raises only afterwards.
    it 'names the rule of a refusal that is no query response at all' do
      audit_trail.message_received(message: misrooted_refusal, message_id: 'message-passerelle')

      expect(journalled).to have_attributes(event_type: 'error_received', edm_error_code: nil)
      expect(journalled.detail).to include('R-EDM-ERR-S001')
    end

    def doubled_specification
      envelope_with_body('erreurObjetIntrouvable') do |body|
        body.sub(%r{<rim:Slot name="SpecificationIdentifier">.*?</rim:Slot>}m) { |found| found * 2 }
      end
    end

    def misrooted_refusal
      envelope_with_body('erreurObjetIntrouvable') { |body| body.gsub('query:QueryResponse', 'query:QueryRequest') }
    end
  end

  # Chapter 4.8 lists « Preview Location » among what an evidence requester logs
  # of an error response, in both flows. Chapter 4.4 §4.3.2 says what it is
  # worth beyond the detour: the address « may provide an additional correlation
  # of complex flows beside `ExchangeId` », being reused by the request that
  # follows.
  describe 'an answer asking for a preview' do
    let(:message) { RetrievedMessageParser.new(built_envelope('erreurAutorisationRequise')) }

    before { audit_trail.message_received(message:, message_id: 'message-passerelle') }

    it 'records the address the correspondent declared' do
      expect(journalled).to have_attributes(
        event_type: 'error_received',
        edm_error_code: EdmException::AUTHORIZATION.code,
        preview_location: 'https://previsualisation.example.si/espace?jeton=abc',
      )
    end
  end

  # An address France refused to follow is exactly the one a dispute will be
  # about, so the journal keeps it as it arrived: a log archives, it does not
  # vet. The scheme is vetted where it decides something — the value the exchange
  # keeps and hands back to the French service provider, which is what sends the
  # user there, and the console, which makes an `href` of it.
  describe 'a preview at an address France would not follow' do
    let(:message) { RetrievedMessageParser.new(hostile_preview('javascript:alert(document.domain)')) }

    it 'records it all the same, as declared' do
      audit_trail.message_received(message:, message_id: 'message-passerelle')

      expect(journalled.preview_location).to eq('javascript:alert(document.domain)')
    end
  end

  # A request whose ER agent is missing: readable enough to say what was asked,
  # not enough to say who asked. What was read must survive what was not.
  describe 'a request one field of which cannot be read' do
    let(:message) { envelope_with_body('requete') { |body| body.sub('>ER<', '>IP<') } }

    it 'keeps the fields it did read' do
      audit_trail.message_received(message:, message_id: 'message-passerelle')

      expect(journalled).to have_attributes(
        event_type: 'request_received',
        request_id: 'urn:uuid:cdd87e02-2bdc-4ce6-bdc9-79e05adae700',
        procedure_code: '00',
        requesting_authority_id: nil,
        # The country travels on that same agent's address, and nowhere else.
        country_code: nil,
        # Never unreadable — it comes from our own configuration — so it must
        # not go down with the correspondent's.
        providing_authority_id: Settings.french_provider_identity[:id],
      )
    end
  end

  # `R-EDM-REQ-S004` makes the parser refuse an identifier of the wrong shape,
  # and this reader is the one that meets that refusal first: chapter 4.8 has
  # the arrival journalled before anything is made of the body. The line must
  # therefore survive it — an arrival nobody recorded is what article 17
  # forbids, and the identifier is the only field that cannot be kept.
  describe 'a request whose own identifier is not a UUID' do
    let(:message) { envelope_with_body('requete') { |body| body.sub(/id="urn:uuid:[^"]*"/, 'id="pas-un-uuid"') } }

    it 'records the arrival, keeping every field but the one it could not read' do
      audit_trail.message_received(message:, message_id: 'message-passerelle')

      expect(journalled).to have_attributes(
        event_type: 'request_received',
        request_id: nil,
        procedure_code: '00',
        requesting_authority_id: '00000000000002',
        country_code: 'FR',
      )
    end

    # The column goes empty, the body does not: chapter 4.8 asks for the first
    # MIME part whole, and that is where what the correspondent actually wrote
    # survives — the only place an operator can still read it.
    it 'keeps in the body the identifier it refused to record' do
      audit_trail.message_received(message:, message_id: 'message-passerelle')

      expect(journalled.regrep_body).to include('pas-un-uuid')
    end
  end

  # Article 17 asks for the errors as much as the exchanges: a message too
  # malformed to answer is exactly the one an operator will come looking for.
  describe 'a message whose body cannot be read' do
    let(:message) { envelope_with_body('requete') { |body| body.sub('QueryRequest', 'Charabia') } }

    it 'records it all the same, on what the header alone gives' do
      expect { audit_trail.message_received(message:, message_id: 'message-passerelle') }.not_to raise_error

      expect(journalled).to have_attributes(
        event_type: 'request_received',
        conversation_id: '1589c463-ccb7-4c0e-8044-c7198d844c16',
        request_id: nil,
      )
    end

    # The whole point of reading the part past Nokogiri: the bytes nobody could
    # make sense of are the ones an auditor most needs, and the gateway has
    # already destroyed them.
    it 'keeps the bytes it could make nothing of' do
      audit_trail.message_received(message:, message_id: 'message-passerelle')

      expect(journalled.regrep_body).to include('Charabia')
      expect(journalled).to have_attributes(regrep_mime_type: 'application/x-ebrs+xml', request_id: nil)
    end
  end

  # Nothing in the TDD fixes an encoding, and the chapter asks for the content
  # whole. Kept as it came, then, rather than refused or transcoded — the log
  # holds what circulated, well formed or not, and the console showing it garbled
  # is a defect of the screen, not of the trace.
  describe 'a message whose first part is not encoded in UTF-8' do
    let(:message) { envelope_with_body('requete') { "<query:QueryRequest>\xE9</query:QueryRequest>" } }

    it 'keeps the bytes as they came' do
      audit_trail.message_received(message:, message_id: 'message-passerelle')

      expect(journalled).to have_attributes(
        event_type: 'request_received',
        regrep_mime_type: 'application/x-ebrs+xml',
      )
      expect(journalled.regrep_body.bytes).to include(0xE9)
    end
  end

  # What the header declares, and not what it ought to declare: chapter 4.7.1
  # fixes `eb:PartInfo[1]` as the RegRep document, so a correspondent placing
  # something else there is the discrepancy an auditor comes to see.
  describe 'a message whose first part is not the one the chapter fixes' do
    let(:message) do
      RetrievedMessageParser.new(real_envelope('requete').sub('application/x-ebrs+xml', 'application/pdf'))
    end

    it 'records the type as declared, uncorrected' do
      audit_trail.message_received(message:, message_id: 'message-passerelle')

      expect(journalled).to have_attributes(event_type: 'request_received', regrep_mime_type: 'application/pdf')
      expect(journalled.regrep_body).to include('QueryRequest')
    end
  end

  describe 'a message announcing a part that is not there' do
    let(:message) { envelope_without('requete', '//ws:retrieveMessageResponse/payload') }

    it 'records the arrival all the same, with nothing to show for the part' do
      expect { audit_trail.message_received(message:, message_id: 'message-passerelle') }.not_to raise_error

      expect(journalled).to have_attributes(
        event_type: 'request_received',
        regrep_mime_type: nil,
        regrep_body: nil,
        conversation_id: '1589c463-ccb7-4c0e-8044-c7198d844c16',
      )
    end
  end

  # These never reach the gateway, so no Domibus log holds them.
  describe 'a call this application turns down' do
    it 'records the refusal and its reason' do
      audit_trail.request_refused(requester_id: '00000000000002', procedure_code: 'T3', country_code: 'FI',
        reason: 'Démarche inconnue')

      expect(journalled).to have_attributes(
        event_type: 'request_refused',
        evidence_requester_id: '00000000000002',
        procedure_code: 'T3',
        country_code: 'FI',
        detail: 'Démarche inconnue',
        conversation_id: nil,
      )
    end

    # A refusal by the gateway comes later than the others: `OpenExchange`
    # has run, so there is an exchange to hang the refusal on.
    it 'names both the exchange and the conversation when one was already opened' do
      exchange = create(:exchange)

      audit_trail.request_refused(
        requester_id: '00000000000002', procedure_code: '00', country_code: 'FI',
        reason: 'Connexion refusée', exchange:,
      )

      expect(journalled).to have_attributes(
        exchange_id: exchange.exchange_id,
        conversation_id: exchange.conversation_id,
      )
    end
  end

  # Chapter 4.8 asks both its tables for it, so the duty runs both ways. What
  # France emits is
  # journalled from the envelope that carried it, so the log holds the message
  # as submitted and not a second rendering of it.
  describe 'what the journal keeps of what France sends' do
    let(:first_part) do
      MimePart.new(mime_type: 'application/x-ebrs+xml', content_id: 'cid:x@oots.fr',
        content: '<query:QueryRequest/>')
    end
    let(:ebms_header) { '<eb:Messaging xmlns:eb="http://docs.oasis-open.org/ebxml-msg/ebms/v3.0/ns/core/200704/"/>' }
    let(:answered) do
      { exchange: nil, message: RetrievedMessageParser.new(real_envelope('requete')), requester: nil,
        provider: nil, request_id: 'urn:uuid:x', response_id: 'urn:uuid:y', message_id: 'message-passerelle',
        first_part:, ebms_header: }
    end

    it 'keeps the request it submitted' do
      audit_trail.request_sent(exchange: create(:exchange), requester: nil, provider: nil, beneficiary: nil,
        evidence_type: nil, request_id: 'urn:uuid:x', message_id: 'message-passerelle', first_part:, ebms_header:)

      expect(journalled).to have_attributes(
        event_type: 'request_sent',
        regrep_mime_type: 'application/x-ebrs+xml',
        regrep_body: '<query:QueryRequest/>',
        ebms_header:,
      )
    end

    # CA18 of OOTS-67 — chapter 4.8 §3.1, « Content of the PreviewLocation
    # slot and URL visited by user »: the second request names the link the
    # user was presented, and the return through France's relay is recorded.
    it 'keeps the link a second request presented, and the return that followed' do
      exchange = create(:exchange, :preview_confirmed)

      audit_trail.request_sent(exchange:, requester: nil, provider: nil, beneficiary: nil, evidence_type: nil,
        request_id: 'urn:uuid:x', message_id: 'message-passerelle', first_part:, ebms_header:,
        preview_location: 'https://ap.example.si/espace?returnurl=x')
      expect(journalled).to have_attributes(event_type: 'request_sent',
        preview_location: 'https://ap.example.si/espace?returnurl=x')

      returned = PublicAddress.preview_return(exchange.return_token)
      audit_trail.return_to_procedure(exchange:, location: returned)
      expect(journalled).to have_attributes(event_type: 'return_to_procedure', exchange_id: exchange.exchange_id,
        conversation_id: exchange.conversation_id, preview_location: returned)
    end

    # CA1 to CA3 of OOTS-254: on the 1.2 line the header names no exchange, and
    # the answer goes under the one France minted for the request.
    it 'names the exchange the request was answered under, before the header' do
      exchange = create(:exchange, :received, :legacy_line)
      legacy = answered.merge(exchange:, message: earlier_line_envelope)

      audit_trail.response_sent(**legacy, evidence: nil)
      expect(journalled).to have_attributes(exchange_id: exchange.exchange_id,
        conversation_id: legacy[:message].conversation_id)

      audit_trail.error_sent(**legacy, exception: EdmException::OBJECT_NOT_FOUND)
      expect(journalled.exchange_id).to eq(exchange.exchange_id)

      audit_trail.answer_not_sent(**legacy, reason: 'connexion refusée')
      expect(journalled.exchange_id).to eq(exchange.exchange_id)
    end

    it 'keeps what the header named where the request was answered under no exchange' do
      audit_trail.response_sent(**answered, evidence: nil)

      expect(journalled.exchange_id).to eq(answered[:message].exchange_id)
    end

    it 'keeps the answer and the refusal alike' do
      audit_trail.response_sent(**answered, evidence: nil)
      expect(journalled).to have_attributes(event_type: 'response_sent', regrep_body: first_part.content,
        ebms_header:)

      audit_trail.error_sent(**answered, exception: EdmException::OBJECT_NOT_FOUND)
      expect(journalled).to have_attributes(event_type: 'error_sent', regrep_body: first_part.content,
        ebms_header:, evidence_identifier: nil)
    end

    # Chapter 4.8 asks the response flow for the evidence identifier from the
    # data service as much as from the requester, so what France answers with
    # says which document it was — and an answer carrying none says so by
    # leaving the column empty rather than by inventing a value.
    it 'names the evidence its own answer carried, and names none when it carried none' do
      carried = Evidence.new(identifier: 'urn:uuid:z',
        part: MimePart.new(mime_type: 'application/pdf', content_id: 'cid:doc@oots.eu', content: 'un document'))

      audit_trail.response_sent(**answered, evidence: carried)
      expect(journalled).to have_attributes(
        event_type: 'response_sent', evidence_identifier: 'urn:uuid:z',
        evidence_digest: Digest::SHA256.hexdigest('un document'),
        evidence_mime_type: 'application/pdf',
        evidence_content_id: 'cid:doc@oots.eu',
      )

      audit_trail.response_sent(**answered, evidence: nil)
      expect(journalled).to have_attributes(
        event_type: 'response_sent', evidence_identifier: nil, evidence_digest: nil,
        evidence_mime_type: nil, evidence_content_id: nil,
      )
    end

    # One line covers both answers, so it is the only one that has to work out
    # which it is holding. Asserted here rather than only through the
    # interactor, where the choice of answer and the failure to send it are
    # entangled.
    it 'keeps the answer the gateway would not take, refusal and document alike' do
      unsent = answered.merge(message_id: nil)

      audit_trail.answer_not_sent(**unsent, reason: 'connexion refusée')
      expect(journalled).to have_attributes(
        event_type: 'answer_not_sent', ebms_action: EbmsAction::EXECUTE_QUERY_RESPONSE,
        edm_error_code: nil, message_id: nil, detail: 'connexion refusée',
        regrep_body: first_part.content, ebms_header:,
      )

      audit_trail.answer_not_sent(**unsent, exception: EdmException::OBJECT_NOT_FOUND, reason: 'connexion refusée')
      expect(journalled).to have_attributes(
        ebms_action: EbmsAction::EXCEPTION_RESPONSE, edm_error_code: 'EDM:ERR:0004',
      )
    end

    # OOTS-390, RG6: the same columns, under the type that says nothing tells
    # whether the gateway took it.
    it 'keeps the answer the gateway may have taken, refusal and document alike' do
      unknown = answered.merge(message_id: nil)

      audit_trail.answer_outcome_unknown(**unknown, reason: 'Net::ReadTimeout')
      expect(journalled).to have_attributes(
        event_type: 'answer_outcome_unknown', ebms_action: EbmsAction::EXECUTE_QUERY_RESPONSE,
        edm_error_code: nil, message_id: nil, detail: 'Net::ReadTimeout', evidence_digest: nil,
        regrep_body: first_part.content, ebms_header:,
      )

      audit_trail.answer_outcome_unknown(**unknown, exception: EdmException::OBJECT_NOT_FOUND, reason: 'Net::ReadTimeout')
      expect(journalled).to have_attributes(
        event_type: 'answer_outcome_unknown',
        ebms_action: EbmsAction::EXCEPTION_RESPONSE, edm_error_code: 'EDM:ERR:0004',
      )
    end
  end

  # An arrival nobody can make anything of still leaves a line: an incomplete
  # trace is worth more than none, and the gateway has erased the message by the
  # time we know we cannot use it.
  describe 'a message whose action no handler claims' do
    let(:message) { RetrievedMessageParser.new(real_envelope('requete').sub('ExecuteQueryRequest', 'SomethingElse')) }

    it 'names the action, and keeps what the header did carry' do
      audit_trail.message_unhandled(message:, message_id: 'message-passerelle')

      expect(journalled).to have_attributes(
        event_type: 'message_unhandled',
        ebms_action: 'SomethingElse',
        conversation_id: '1589c463-ccb7-4c0e-8044-c7198d844c16',
        exchange_id: '1647038b-7eaf-4711-b738-d5d83f96fa7b',
        message_id: 'message-passerelle',
        detail: 'Aucun traitement pour l\'action ebMS « SomethingElse »',
      )
    end

    # The same net as every other unreadable field: what the body would have
    # added is dropped rather than raised, so the line survives without it.
    it 'writes the line without the part when the part cannot be read either' do
      allow(message).to receive(:first_part).and_raise(UnreadableMessageError, 'partie illisible')

      audit_trail.message_unhandled(message:, message_id: 'message-passerelle')

      expect(journalled).to have_attributes(
        event_type: 'message_unhandled', ebms_action: 'SomethingElse',
        regrep_mime_type: nil, regrep_body: nil,
      )
    end
  end

  # The `eb:PartInfo` stays: the header keeps announcing a part the body of the
  # envelope no longer delivers.
  def envelope_without_evidence_payload
    document = Nokogiri::XML(real_envelope('reponseAvecPieceJointe'))
    document.xpath('//payload').find { |payload| payload['payloadId'].include?('pdf') }.remove

    document.to_xml
  end

  def hostile_preview(location)
    document = Nokogiri::XML(built_envelope('erreurAutorisationRequise'))
    value = document.xpath('//payload/value').first
    body = Base64.decode64(value.text).sub(/(<rim:Slot name="PreviewLocation">.*?<rim:Value>)[^<]*/m, "\\1#{location}")
    value.content = Base64.strict_encode64(body)

    document.to_xml
  end
end
