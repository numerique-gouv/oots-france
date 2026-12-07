require 'rails_helper'

# The inbound side: another member state asks France for evidence. Nothing here
# was covered before — the only path ever exercised was the happy one, and only
# by the end-to-end scenarios, which need a live gateway.
#
# Put to the chain and not to any of its four steps: what an answer is worth is
# what leaves through the gateway and what the log holds of it, and no step of
# the chain produces either on its own. The steps are unit-tested by what they
# refuse, in their own files next door.
RSpec.describe EvidenceProvision::Answer do
  include ActiveSupport::Testing::TimeHelpers

  subject(:answer) do
    described_class.call(message:, exchange: correlated(message), gateway:,
      uuid: Oots::SequentialUuids.new, audit_trail: AuditTrail.new)
  end

  let(:gateway) { gateway_accepting_submissions }
  let(:message) { RetrievedMessageParser.new(real_envelope('requete')) }

  # The instant the fixtures of `incoming/reel/` were captured on a real gateway.
  # Their ebMS timestamp ages with the calendar, so every request of this file
  # would turn into a timeout of chapter 4.4 as the days pass; pinning the clock
  # there keeps them inside the interval. Named rather than read off `message`,
  # which one group deliberately makes unreadable.
  CAPTURED_AT = '2026-08-11T09:22:22.000Z'.freeze

  before { travel_to(Time.zone.parse(CAPTURED_AT)) }

  # The captured request asks for a type of another member state, which France
  # does not serve (`ServedEvidenceType`): every envelope of this file asks for
  # one it declares instead, the procedure it names left as captured.
  def real_envelope(name)
    document = Nokogiri::XML(super)
    rewrite_body(document) { |body| asking_for_a_served_type(body) }

    document.to_xml
  end

  # The capture as it came, asking for a type France does not serve.
  def unserved_request = RetrievedMessageParser.new(read_fixture('incoming/reel/requete.xml'))

  def submitted = gateway_body.then { |body| Nokogiri::XML(decoded_payload(body)) }

  it 'serves the evidence for the system-check procedure' do
    answer

    expect(submitted.root.name).to eq('QueryResponse')
    expect(status_of(submitted)).to end_with('Success')
  end

  # Chapter 4.8 puts the evidence response identifier and the fingerprint of the
  # evidence among what a provider must log.
  it 'journals what France answered' do
    answer

    expect(AuditEvent.last).to have_attributes(
      event_type: 'response_sent',
      conversation_id: message.conversation_id,
      message_id: 'message-passerelle',
      exchange_id: message.exchange_id,
      request_id: message.body.request_id,
      edm_error_code: nil,
      evidence_digest: Digest::SHA256.hexdigest(attached_document),
      # The identifier of France's own answer: chapter 4.8 walks the
      # non-repudiation chain from it, and it is what `Answers::Served` carries.
      response_id: identifier_of(submitted),
      # And the identifier of the document that answer carried, which the same
      # chapter asks the data service for as much as the requester. Read back
      # from the message the gateway was handed, so nothing but the value that
      # circulated can satisfy it.
      evidence_identifier: evidence_identifier_of(submitted),
      # « For evidence content referenced using `rim:RepositoryItemRef`
      # elements, MIME type and MIME content identifier », starred for the data
      # service too. Read back from the reference the submitted body makes of
      # the attachment, so a second `cid:` minted beside it would not pass.
      evidence_mime_type: Attachment::MIME_TYPE,
      evidence_content_id: repository_item_ref_of(submitted),
      # Where France answers, the country logged is the one the request named:
      # `R-EDM-REQ-C073` puts it on the agent classified `ER`, and France's own
      # response carries no address for that agent.
      country_code: 'FR',
    )
  end

  # Chapter 4.8 asks the response flow for « MIME type and full content of first
  # MIME part » too, in the second of its two tables. Read against
  # what the gateway was handed, so no second rendering can stand in for it.
  it 'journals the very first MIME part it submitted' do
    answer

    expect(AuditEvent.last).to have_attributes(
      regrep_mime_type: 'application/x-ebrs+xml',
      regrep_body: decoded_payload(gateway_body),
    )
  end

  it 'journals the very ebMS header it submitted' do
    answer

    message_id = Nokogiri::XML(gateway_body).at_xpath('//eb:MessageId', OotsNamespaces::NAMESPACES).text

    expect(AuditEvent.last.ebms_header).to start_with('<eb:Messaging').and include(message_id)
  end

  it 'attaches a document it produced for this very answer' do
    answer

    expect(Nokogiri::XML(gateway_body).xpath('//payload').size).to eq(2)
    expect(attached_document).to start_with('%PDF')
    expect(attached_document).not_to eq(Rails.root.join('assets/drapeau.pdf').binread)
  end

  # RG6: « un pdf différent ». The two answers are drawn on one frozen clock, so
  # nothing but the evidence identifier can tell their documents apart — which is
  # the whole of what the rule asks, and why the real generator is used here
  # where the rest of the file takes the sequential one.
  it 'attaches a different document to each answer it serves' do
    expect([served_document, served_document].uniq.size).to eq(2)
  end

  # RG3, and the whole reason the order of `ChooseAnswer#served` is what it is:
  # the document and the slot that dates it come from a single reading of the
  # clock, not from two that happen to agree.
  #
  # The clock is set ticking for this example alone. The rest of the file freezes
  # time for an unrelated reason — the captured fixtures would age past the
  # timeout of chapter 4.4 — and a clock that does not move would make this
  # proof vacuous: two independent readings would coincide, and a document
  # reading its own would pass exactly as one sharing the response's.
  it 'dates the document with the very instant the response says the evidence was issued at' do
    allow(Clock).to receive(:new).and_return(ticking_clock)

    answer

    said_at = Time.zone.parse(issued_at_of(submitted)).in_time_zone
    expect(text_of(attached_document)).to include(said_at.strftime('%H:%M:%S'))
  end

  # CA7: the document names the evidence the response announces, so a reader
  # holding one can tell it is the other's.
  it 'prints in that document the identifier the response gives the evidence' do
    answer

    expect(text_of(attached_document)).to include(evidence_identifier_of(submitted))
  end

  # France serves on the evidence type asked for, whatever the procedure: a
  # request naming any procedure of the list is answered through the very
  # objects that answer the system check, and with a document produced the same
  # way.
  describe 'another procedure, asking for a type it serves' do
    let(:message) { request_for('U1') }

    it 'answers a successful response reproducing what the request declared' do
      answer

      expect(submitted.root.name).to eq('QueryResponse')
      expect(status_of(submitted)).to end_with('Success')
      expect(subject_family_name_of(submitted)).to eq(message.body.beneficiary.family_name)
      expect(requester_identifier_of(submitted)).to eq(message.body.requester.id)
      expect(evidence_type_of(submitted)).to eq(message.body.evidence_type.id)
    end

    it 'attaches a document it produced for this very answer' do
      answer

      expect(attached_document).to start_with('%PDF')
      expect(attached_document).not_to eq(Rails.root.join('assets/drapeau.pdf').binread)
    end

    it 'journals the fingerprint of the document it actually served' do
      answer

      expect(AuditEvent.last).to have_attributes(
        event_type: 'response_sent',
        evidence_digest: Digest::SHA256.hexdigest(attached_document),
      )
    end
  end

  # Any type France holds no document of, whatever the procedure: no provider is
  # connected for it, and France says so with the code the TDD prescribe —
  # « Object not found » (chapter 4.5.3) — rather than staying silent.
  describe 'a type it does not serve' do
    let(:message) { unserved_request }

    it 'answers EDM:ERR:0004' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0004')
    end

    it 'journals the refusal under the code it answered with' do
      answer

      expect(AuditEvent.last).to have_attributes(event_type: 'error_sent', edm_error_code: 'EDM:ERR:0004',
        country_code: 'FR', evidence_identifier: nil)
    end

    it 'keeps the rs:Exception it sent, as it sent it' do
      answer

      expect(AuditEvent.last.regrep_body).to eq(decoded_payload(gateway_body))
      expect(AuditEvent.last.regrep_body).to include('rs:Exception')
    end
  end

  # `R-EDM-REQ_EDM-RESP-15` and `-16`, `R-ebMS_EDM-RESP-01` and `-02` (FATAL):
  # the provider the Data Service Directory of acceptance publishes for France.
  describe 'a request naming the provider the Data Service Directory publishes' do
    PUBLISHED_ID = '00000000-0000-0000-0000-000000000000'.freeze
    PUBLISHED_SCHEME = 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR'.freeze

    let(:message) { envelope_with_body('requete') { |body| naming_the_published_provider(body) } }
    let(:header) { Nokogiri::XML(gateway_body) }

    def naming_the_published_provider(body)
      body.sub(Fixtures::PROVIDER_AGENT) do
        %(<sdg:Agent><sdg:Identifier schemeID="#{PUBLISHED_SCHEME}">#{PUBLISHED_ID}</sdg:Identifier>) \
          '<sdg:Name lang="EN">FR - Test Evidence Provider</sdg:Name></sdg:Agent>'
      end
    end

    def provider_agents = submitted.xpath("//rim:Slot[@name='EvidenceProvider']//sdg:Agent", SlotReading::NAMESPACES)

    def announced_provider
      identifier = provider_agents.first.at_xpath('sdg:Identifier', SlotReading::NAMESPACES)
      [identifier.text, identifier['schemeID']]
    end

    def original_sender
      property = header.at_xpath("//eb:Property[@name='originalSender']", OotsNamespaces::NAMESPACES)
      [property.text, property['type']]
    end

    def received_final_recipient = [message.final_recipient.id, message.final_recipient.type_id]

    shared_examples 'an answer announcing the provider the request names' do
      it 'announces it as the one agent classified EP, under its scheme' do
        answer

        expect(provider_agents.size).to eq(1)
        expect(provider_agents.first.at_xpath('sdg:Classification', SlotReading::NAMESPACES).text).to eq('EP')
        expect(announced_provider).to eq([PUBLISHED_ID, PUBLISHED_SCHEME])
      end

      it 'names it as the request does, and not as the configuration does' do
        answer

        names = provider_agents.first.xpath('sdg:Name', SlotReading::NAMESPACES).map { |name| [name['lang'], name.text] }
        expect(names).to eq([['EN', 'FR - Test Evidence Provider']])
        expect(provider_agents.to_xml).not_to include(Settings.french_provider_identity[:id])
      end

      # `R-ebMS_ebMS-07` and `-08`: the header copies the request's, swapped.
      it 'leaves the original sender of the header to the final recipient of the request' do
        answer

        expect(original_sender).to eq(received_final_recipient)
      end

      it 'journals it as the providing authority of the response' do
        answer

        expect(AuditEvent.last).to have_attributes(event_type: 'response_sent',
          providing_authority_id: PUBLISHED_ID, providing_authority_scheme: PUBLISHED_SCHEME)
      end
    end

    context 'when France serves the evidence on the 2.0 line' do
      it_behaves_like 'an answer announcing the provider the request names'
    end

    context 'when France serves the evidence on the 1.2 line' do
      let(:message) { earlier_line_envelope { |body| naming_the_published_provider(body) } }

      before { create(:exchange, :legacy_line, incoming: true, conversation_id: message.conversation_id) }

      it_behaves_like 'an answer announcing the provider the request names'
    end

    context 'when France announces the evidence for later' do
      let(:message) do
        envelope_with_body('requete') do |body|
          naming_the_published_provider(body)
            .sub(/(<rim:Slot name="Procedure">.*?<rim:Value>)[^<]*/m, "\\1#{ProcedureCode::BIRTH_REGISTRATION}")
        end
      end

      it_behaves_like 'an answer announcing the provider the request names'
    end

    context 'when no evidence matches the user' do
      let(:message) do
        envelope_with_body('requete') { |body| asking_for_type(naming_the_published_provider(body), Fixtures::UNMATCHED_TYPE) }
      end

      it_behaves_like 'an answer announcing the provider the request names'
    end

    # The error response keeps the identity of the configuration: no rule of
    # `EDM-REQ_EDM-ERR.sch` ties its `ErrorProvider` to the request.
    context 'when France refuses the request' do
      let(:message) do
        envelope_with_body('requete') { |body| asking_for_type(naming_the_published_provider(body), 'inconnu') }
      end

      it 'answers under the identity of the configuration' do
        answer

        expect(AuditEvent.last).to have_attributes(event_type: 'error_sent',
          providing_authority_id: Settings.french_provider_identity[:id])
      end

      it 'leaves the original sender of the header to the final recipient of the request' do
        answer

        expect(original_sender).to eq(received_final_recipient)
      end

      # On a deployment the configuration names the provider France publishes
      # at the Data Service Directory, scheme included.
      it 'answers under the scheme the configuration declares' do
        with_environment('IDENTIFIANT_FOURNISSEUR_FRANCAIS' => PUBLISHED_ID,
          'TYPE_IDENTIFIANT_FOURNISSEUR_FRANCAIS' => PUBLISHED_SCHEME) do
          answer
        end

        error_provider = submitted.at_xpath("//rim:Slot[@name='ErrorProvider']//sdg:Identifier", SlotReading::NAMESPACES)
        expect([error_provider.text, error_provider['schemeID']]).to eq([PUBLISHED_ID, PUBLISHED_SCHEME])
      end
    end
  end

  # Chapter 4.5.2: France holds no document it merely has to wait for, so one
  # procedure is designated to answer the announcement — stub 10. What matters
  # is that the message exists and is confronted with the response rules.
  describe 'the procedure it answers with a deferral' do
    let(:message) { request_for(ProcedureCode::BIRTH_REGISTRATION) }

    it 'answers a response whose status announces the evidence for later' do
      answer

      expect(submitted.root.name).to eq('QueryResponse')
      expect(status_of(submitted)).to end_with('Unavailable')
    end

    # `R-EDM-RESP-S045`: the slot a deferral must carry, and that
    # `R-EDM-RESP-S014` forbids to any other status.
    it 'names the date the evidence will be available' do
      answer

      expect(available_at_of(submitted))
        .to eq((Time.current + DeferredResponseBuilder::DEFERRAL).utc.iso8601(3))
    end

    it 'attaches no document, having none to attach' do
      answer

      expect(Nokogiri::XML(gateway_body).xpath('//payload').size).to eq(1)
    end

    # A response did go out, and it carried nothing: the journal says both.
    it 'journals a response sent, with no fingerprint' do
      answer

      expect(AuditEvent.last).to have_attributes(
        event_type: 'response_sent', edm_error_code: nil, evidence_digest: nil,
        evidence_mime_type: nil, evidence_content_id: nil, evidence_identifier: nil,
        response_id: identifier_of(submitted),
      )
    end

    it 'settles the exchange France opened as deferred, carrying the date' do
      create(:exchange, incoming: true, exchange_id: message.exchange_id, country_code: nil)

      answer

      expect(Exchange.sole).to have_attributes(
        status: 'deferred',
        response_available_at: Time.current + DeferredResponseBuilder::DEFERRAL,
      )
    end

    # The guard on the distribution format sits above the deferral, and this is
    # the only example that reads it on a procedure other than the system check.
    it 'refuses a format it does not serve before announcing anything' do
      allow(message.body).to receive(:evidence_type)
        .and_return(EvidenceType.new(id: 'x', descriptions: {}, distribution_formats: ['application/xml']))

      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0007')
    end

    # Chapter 4.4 wants an exceeded interval answered « instead of a successful
    # response »: a correspondent that has given up has no use for a date.
    it 'answers the timeout instead once the request is past its interval' do
      travel_to(Time.zone.parse(CAPTURED_AT) + Settings.provider_timeout + 1.second)

      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0005')
    end
  end

  # `R-EDM-REQ-C032` asks for one `sdg:DistributedAs` at least, and chapter
  # 4.5.1 §3.5 names what a second is for: a human-readable fallback beside a
  # structured format. France holds one document, so it answers as soon as the
  # PDF is among the formats asked for, whatever its rank.
  describe 'a request asking for several distributions' do
    def asking_for(*formats)
      distributions = formats.map do |format|
        "<sdg:DistributedAs><sdg:Format>#{format}</sdg:Format></sdg:DistributedAs>"
      end

      envelope_with_body('requete') do |body|
        body.sub(%r{<sdg:DistributedAs>.*?</sdg:DistributedAs>}m) { distributions.join }
      end
    end

    context 'when the PDF is the second one asked for' do
      let(:message) { asking_for('application/xml', Attachment::MIME_TYPE) }

      it 'serves the document it produces' do
        answer

        expect(status_of(submitted)).to end_with('Success')
        expect(attached_document).to start_with('%PDF')
      end

      # The answer describes the distribution served and not one echoed from the
      # request, which names two: there is no single format to copy back.
      it 'announces the format it served' do
        answer

        expect(served_format_of(submitted)).to eq(Attachment::MIME_TYPE)
      end
    end

    context 'when the PDF is the first one asked for' do
      let(:message) { asking_for(Attachment::MIME_TYPE, 'application/xml') }

      it 'answers exactly the same thing, the order deciding nothing' do
        answer

        expect(status_of(submitted)).to end_with('Success')
        expect(served_format_of(submitted)).to eq(Attachment::MIME_TYPE)
      end
    end

    context 'when none of them is the one France serves' do
      let(:message) { asking_for('application/xml', 'image/png') }

      it 'answers EDM:ERR:0007' do
        answer

        expect(code_of(submitted)).to eq('EDM:ERR:0007')
      end
    end

    # A distribution present but naming no format keeps `R-EDM-REQ-C032`, which
    # counts the element alone — so it is not refused as invalid, it simply
    # asks for nothing France serves. Replayed here and not at the parser only,
    # because what the correspondent receives is the whole point of the
    # distinction with the case below.
    context 'when its only distribution names no format' do
      let(:message) do
        envelope_with_body('requete') do |body|
          body.sub(%r{<sdg:DistributedAs>.*?</sdg:DistributedAs>}m, '<sdg:DistributedAs/>')
        end
      end

      it 'answers EDM:ERR:0007, naming no rule' do
        answer

        expect(code_of(submitted)).to eq('EDM:ERR:0007')
        expect(detail_of(submitted)).to be_nil
      end
    end

    # An invalid request and not a missing capability: `R-EDM-REQ-C032` is
    # FATAL, so its identifier is what the correspondent gets back.
    context 'when it asks for no distribution at all' do
      let(:message) { asking_for }

      it 'answers EDM:ERR:0003 naming R-EDM-REQ-C032' do
        answer

        expect(code_of(submitted)).to eq('EDM:ERR:0003')
        expect(detail_of(submitted)).to eq('R-EDM-REQ-C032')
      end
    end
  end

  # `R-EDM-REQ-C043` matches on `normalize-space(text())` and `R-EDM-REQ-C040`
  # with the `i` flag: what those two admit, France serves. The whole chain is
  # exercised here and not the reader alone, since what is at stake is the value
  # the journal of article 17 records and the one the answer echoes.
  describe 'a subject the rules accept once normalised' do
    def described_with(&) = envelope_with_body('requete', &)

    context 'when the date of birth is padded with blanks' do
      let(:message) do
        described_with do |body|
          body.sub(%r{<sdg:DateOfBirth>.*?</sdg:DateOfBirth>}m,
            "<sdg:DateOfBirth>\n    1978-09-09\n  </sdg:DateOfBirth>")
        end
      end

      it 'serves the evidence rather than refusing a conformant request' do
        answer

        expect(status_of(submitted)).to end_with('Success')
      end

      it 'echoes the normalised date' do
        answer

        expect(date_of_birth_of(submitted)).to eq('1978-09-09')
      end
    end

    # A time zone is what `xs:date` admits and the `$` of the rule excludes.
    context 'when the date of birth carries a time zone' do
      let(:message) do
        described_with do |body|
          body.sub(%r{<sdg:DateOfBirth>.*?</sdg:DateOfBirth>}m, '<sdg:DateOfBirth>1978-09-09Z</sdg:DateOfBirth>')
        end
      end

      it 'answers EDM:ERR:0003' do
        answer

        expect(code_of(submitted)).to eq('EDM:ERR:0003')
      end
    end

    context 'when the eIDAS identifier is written in lower case' do
      let(:message) do
        described_with do |body|
          body.sub('<sdg:FamilyName>',
            '<sdg:Identifier schemeID="eidas">es/at/02635542Y</sdg:Identifier><sdg:FamilyName>')
        end
      end

      it 'serves the evidence, the rule being case-insensitive' do
        answer

        expect(status_of(submitted)).to end_with('Success')
      end

      # Echoed as received and not upper-cased: `R-EDM-RESP-C028` carries the
      # same `i` flag, so the case that arrived is the case that conforms.
      it 'echoes the identifier exactly as it arrived' do
        answer

        expect(eidas_identifier_of(submitted)).to eq('es/at/02635542Y')
      end
    end

    # The same rule written twice: `R-EDM-REQ-C051` for the organisation. Its
    # echo is asserted on its own element and not inferred from the person's —
    # `EidasIdentified` is shared, but `sdg:IsAbout` branches, and only this
    # says the legal branch carries the value through.
    context 'when the subject is an organisation identified in lower case' do
      let(:message) do
        envelope_about_an_organisation(legal_person_slot.sub('FR/DE/A2635542Y', 'de/fr/123456789'))
      end

      it 'serves the evidence, as for the natural person' do
        answer

        expect(status_of(submitted)).to end_with('Success')
      end

      it 'echoes the organisation identifier exactly as it arrived' do
        answer

        expect(legal_identifier_of(submitted)).to eq('de/fr/123456789')
      end
    end

    # `R-EDM-REQ-C040` is indifferent to case, so the upper form must travel as
    # untouched as the lower one — a reader that upcased « to normalise » would
    # pass every example above and fail only on this one.
    context 'when the eIDAS identifier is written in upper case' do
      let(:message) do
        described_with do |body|
          body.sub('<sdg:FamilyName>',
            '<sdg:Identifier schemeID="eidas">ES/AT/02635542Y</sdg:Identifier><sdg:FamilyName>')
        end
      end

      it 'echoes it exactly as it arrived' do
        answer

        expect(eidas_identifier_of(submitted)).to eq('ES/AT/02635542Y')
      end
    end
  end

  # An unsupported optional capability, not an invalid request: the correspondent
  # asked for a distribution format we do not serve.
  describe 'a distribution format it does not serve' do
    let(:message) { envelope_with_body('requete') { |body| body.sub('application/pdf', 'application/xml') } }

    it 'answers EDM:ERR:0007' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0007')
    end

    it 'journals the refusal under the code it answered with' do
      answer

      expect(AuditEvent.last).to have_attributes(event_type: 'error_sent', edm_error_code: 'EDM:ERR:0007')
    end
  end

  # The slot is there, so `R-EDM-REQ-S007` counts it and it is its value that
  # fails: a reading no rule numbers, where the missing slot itself now has one.
  describe 'a request it cannot read past the requester' do
    let(:message) do
      envelope_with_body('requete') { |body| body.sub(/(<rim:Slot name="Procedure">.*?<rim:Value>)[^<]*/m, '\\1') }
    end

    # Readable enough to answer, not enough to serve. Silence would teach the
    # correspondent nothing.
    it 'answers EDM:ERR:0003 rather than nothing at all' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0003')
    end

    it 'journals the refusal under the code it answered with' do
      answer

      expect(AuditEvent.last).to have_attributes(event_type: 'error_sent', edm_error_code: 'EDM:ERR:0003')
    end

    # A slot the reader could not find is not a rule with a number: the answer
    # degrades to the bare code rather than inventing an identifier for it.
    it 'writes no detail when no rule names the failure' do
      answer

      expect(detail_of(submitted)).to be_nil
    end
  end

  # Chapter 4.6 through and through: a request that is well formed and still not
  # one France may answer. What the correspondent gets back names the rule.
  describe 'a request that breaks a business rule' do
    let(:message) do
      envelope_with_body('requete') { |body| body.sub(%r{<rim:Slot name="PossibilityForPreview">.*?</rim:Slot>}m, '') }
    end

    it 'answers EDM:ERR:0003 naming the rule it applied' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0003')
      expect(detail_of(submitted)).to eq('R-EDM-REQ-S009')
    end

    # Article 17 asks for the errors as much as the exchanges, and a refusal
    # whose reason is not recorded cannot be answered for afterwards.
    it 'journals the rule alongside the code' do
      answer

      expect(AuditEvent.last).to have_attributes(event_type: 'error_sent', edm_error_code: 'EDM:ERR:0003',
        detail: 'R-EDM-REQ-S009')
    end
  end

  # The seventeen rules of the `EvidenceProviderClassification` slot, and the
  # four that reach the agents of `EvidenceProvider` the request does not
  # designate: an error response names France as the provider and copies back
  # the requester alone, so nothing of what is refused here would travel in the
  # message that refuses it. These all go back.
  describe 'a request whose provider classification names itself by no UUID' do
    let(:message) do
      envelope_with_body('requete') do |body|
        body.sub('<rim:Slot name="EvidenceRequester">') do
          '<rim:Slot name="EvidenceProviderClassification"><rim:SlotValue xsi:type="rim:CollectionValueType" ' \
            'collectionType="urn:oasis:names:tc:ebxml-regrep:CollectionType:Set">' \
            '<rim:Element xsi:type="rim:AnyValueType"><sdg:EvidenceProviderClassification>' \
            '<sdg:Identifier schemeID="https://sr.oots.tech.ec.europa.eu/codelists/DE/Lau2022">FR-MUNICIPALITY' \
            '</sdg:Identifier><sdg:Type>string</sdg:Type>' \
            '<sdg:SupportedValue><sdg:StringValue>11000000</sdg:StringValue></sdg:SupportedValue>' \
            '</sdg:EvidenceProviderClassification></rim:Element></rim:SlotValue></rim:Slot>' \
            '<rim:Slot name="EvidenceRequester">'
        end
      end
    end

    it 'answers EDM:ERR:0003 naming the rule it applied' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0003')
      expect(detail_of(submitted)).to eq('R-EDM-REQ-C019')
    end

    it 'journals the rule alongside the code' do
      answer

      expect(AuditEvent.last).to have_attributes(event_type: 'error_sent', edm_error_code: 'EDM:ERR:0003',
        detail: 'R-EDM-REQ-C019')
    end
  end

  # `R-EDM-REQ-C017` on an agent of the `EvidenceProvider` slot the request does
  # not designate. What travels back is the rule: the `message` of an
  # `rs:Exception` is the literal `EdmException::INVALID_REQUEST` carries,
  # copied from the published code list, and says nothing of the agent. The
  # French sentence that names it is the operator's, and
  # `spec/parsers/evidence_request_parser_spec.rb` is where it is asserted.
  describe 'a request whose second provider agent names no scheme' do
    let(:message) do
      envelope_with_provider_agent do |agent|
        "#{agent}<sdg:Agent><sdg:Identifier>AUTRE</sdg:Identifier>" \
          '<sdg:Name lang="EN">Another provider</sdg:Name></sdg:Agent>'
      end
    end

    it 'answers EDM:ERR:0003 naming the rule it applied' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0003')
      expect(detail_of(submitted)).to eq('R-EDM-REQ-C017')
    end

    it 'journals the rule alongside the code' do
      answer

      expect(AuditEvent.last).to have_attributes(event_type: 'error_sent', edm_error_code: 'EDM:ERR:0003',
        detail: 'R-EDM-REQ-C017')
    end
  end

  # `R-EDM-REQ-S004` (FATAL) on the request, `R-EDM-ERR-S004` on the answer, and
  # `R-EDM-ERR-C025` (FATAL) between the two: the one response that may omit
  # `requestId` is an `rs:InvalidRequestExceptionType`, which is exactly what
  # France answers here. Recopying the malformed identifier would have France
  # sign a response breaking a fatal rule; inventing one would answer a request
  # nobody made.
  describe 'a request whose own identifier is not a UUID' do
    let(:message) do
      envelope_with_body('requete') { |body| body.sub(/id="urn:uuid:[^"]*"/, 'id="pas-un-uuid"') }
    end

    it 'answers EDM:ERR:0003 naming the rule the identifier broke' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0003')
      expect(detail_of(submitted)).to eq('R-EDM-REQ-S004')
    end

    it 'omits requestId rather than echoing what it refused' do
      answer

      expect(submitted.root.attribute('requestId')).to be_nil
    end

    it 'settles the exchange in failure, as any other refusal does' do
      create(:exchange, incoming: true, exchange_id: message.exchange_id, country_code: nil)

      answer

      expect(Exchange.sole).to have_attributes(status: 'failed', edm_error_code: 'EDM:ERR:0003')
    end

    # The journal keeps what it could read: an identifier it could not read is
    # left empty rather than recorded malformed, and the refusal is recorded
    # all the same.
    it 'journals the refusal with no request identifier' do
      answer

      expect(AuditEvent.last).to have_attributes(event_type: 'error_sent', edm_error_code: 'EDM:ERR:0003',
        detail: 'R-EDM-REQ-S004', request_id: nil)
    end
  end

  # Chapter 4.4: « A Data Service MUST reject requests that use identifiers that
  # were used in previously processed requests. »
  describe 'a request whose identifier has already been answered' do
    subject(:answer) do
      described_class.call(message:, gateway:, message_id: 'message-en-cours',
        uuid: Oots::SequentialUuids.new, audit_trail: AuditTrail.new)
    end

    before do
      create(:audit_event, event_type: 'request_received', request_id: message.body.request_id,
        message_id: 'message-precedent')
    end

    it 'refuses it rather than serving the evidence twice' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0003')
      expect(detail_of(submitted)).to eq(EvidenceProvision::ChooseAnswer::REPLAYED_IDENTIFIER)
    end

    # `IncomingMessage::Process` journals an arrival before it dispatches, so
    # the request being answered has a line of its own here. Counting it would
    # make every request its own replay.
    context 'when the only line is the arrival of this very message' do
      before do
        AuditEvent.delete_all
        create(:audit_event, event_type: 'request_received', request_id: message.body.request_id,
          message_id: 'message-en-cours')
      end

      it 'serves the evidence' do
        answer

        expect(status_of(submitted)).to end_with('Success')
      end
    end
  end

  # Chapter 4.4: a Data Service implementing timeout « shall return a timeout
  # exception response … instead of a successful response when the process of
  # processing the request exceeds a configured timeout value ».
  describe 'a request older than the interval France gives itself' do
    before { travel_to(message.sent_at + Settings.provider_timeout + 1.second) }

    it 'answers the timeout exception rather than the evidence' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0005')
    end

    it 'settles the exchange France opened under that code' do
      exchange = create(:exchange, incoming: true, exchange_id: message.exchange_id,
        country_code: nil, procedure_code: nil, evidence_requester_id: nil)

      answer

      expect(exchange.reload).to have_attributes(status: 'failed', edm_error_code: 'EDM:ERR:0005')
    end

    it 'journals the error it sent' do
      answer

      expect(AuditEvent.last).to have_attributes(event_type: 'error_sent', edm_error_code: 'EDM:ERR:0005')
    end

    # « instead of a successful response », and not instead of any response: the
    # two refusals above the guard keep their code however late the request.
    context 'when the type is one France does not serve' do
      let(:message) { unserved_request }

      it 'refuses it as unknown rather than as expired' do
        answer

        expect(code_of(submitted)).to eq('EDM:ERR:0004')
      end
    end

    context 'when the distribution format is one France does not serve' do
      let(:message) { envelope_with_body('requete') { |body| body.sub('application/pdf', 'application/xml') } }

      it 'refuses it as unsupported rather than as expired' do
        answer

        expect(code_of(submitted)).to eq('EDM:ERR:0007')
      end
    end

    # « If a Data Service implements timeout, then … »: one that provides no
    # timeout handling, which chapter 4.4.3 lets a deployment decide, implements
    # none. The antecedent is false, so the evidence goes back however old the
    # request — the behaviour of an absent timeout, not of an infinite one.
    context 'when the deployment provides no timeout handling' do
      before { allow(Settings).to receive(:timeout_enabled?).and_return(false) }

      it 'serves the evidence rather than the timeout exception' do
        answer

        expect(status_of(submitted)).to end_with('Success')
      end

      # Said of the exchange and of the journal too, as the context above says
      # it of the refusal: the answer that went out is the observable one, but
      # a failure written beside it would contradict it in the console.
      it 'settles the exchange as delivered, and journals a response' do
        exchange = create(:exchange, incoming: true, exchange_id: message.exchange_id,
          country_code: nil, procedure_code: nil, evidence_requester_id: nil)

        answer

        expect(exchange.reload).to have_attributes(status: 'delivered', edm_error_code: nil)
        expect(AuditEvent.last.event_type).to eq('response_sent')
      end

      # The interval is not configured on that side, so reading it would raise
      # rather than let the request through.
      it 'reads no interval to decide it' do
        allow(Settings).to receive(:provider_timeout).and_raise(ConfigurationError, 'DELAI_EXPIRATION_FOURNISSEUR_MINUTES')

        expect { answer }.not_to raise_error
      end
    end
  end

  # The one departure that would otherwise vanish whole. `Exchange` does record
  # the failure, but it carries no message, and the gateway never took the
  # answer: nothing else holds the document France had built.
  describe 'a gateway that will not take the answer' do
    let(:gateway) { instance_double(DomibusClient) }

    # OOTS-390, CA1: refused at every attempt, nothing ever left.
    before { fail_submissions(gateway) { it.to_raise(Errno::ECONNREFUSED) } }

    it 'journals the attempt, and still lets the failure surface' do
      expect { answer }.to raise_error(Faraday::ConnectionFailed)

      expect(AuditEvent.sole).to have_attributes(
        event_type: 'answer_not_sent',
        ebms_action: EbmsAction::EXECUTE_QUERY_RESPONSE,
        conversation_id: message.conversation_id,
        exchange_id: message.exchange_id,
        request_id: message.body.request_id,
        country_code: 'FR',
        edm_error_code: nil,
        detail: a_string_including('Connection refused'),
        # The gateway never named the message, there being none: a line
        # carrying one would send an auditor to a *Message Log* that has
        # nothing under it.
        message_id: nil,
      )
    end

    # The whole reason the line exists, asserted against what the gateway was
    # handed rather than against a second rendering of the same builder.
    it 'keeps the body of the answer that never went out' do
      expect { answer }.to raise_error(Faraday::ConnectionFailed)

      expect(AuditEvent.sole).to have_attributes(
        regrep_mime_type: EbmsHeaderBuilder::REGREP_MIME_TYPE,
        regrep_body: decoded_payload(gateway_body),
      )
    end

    context 'when what France was answering was a refusal' do
      let(:message) { unserved_request }

      it 'journals the code the refusal carried, under the action of an exception' do
        expect { answer }.to raise_error(Faraday::ConnectionFailed)

        expect(AuditEvent.sole).to have_attributes(
          event_type: 'answer_not_sent', ebms_action: EbmsAction::EXCEPTION_RESPONSE,
          edm_error_code: 'EDM:ERR:0004',
        )
      end
    end

    # CA2: a fault is the gateway saying it did not take the answer.
    context 'when the gateway refuses the answer with a fault' do
      before { refuse_submissions(gateway) }

      it 'journals the answer as not delivered, under the cause the fault gives' do
        expect { answer }.to raise_error(SubmissionRefused)

        expect(AuditEvent.sole).to have_attributes(event_type: 'answer_not_sent', detail: a_string_including(*refusal_cause))
      end
    end
  end

  # OOTS-390: the request left and nothing says whether the gateway took it. A
  # line saying it did not would be one the code knows it cannot vouch for.
  describe 'a gateway whose taking of the answer is unknown' do
    let(:gateway) { instance_double(DomibusClient) }

    def submit_requests = a_request(:post, 'http://domibus:8080/domibus/services/wsplugin/submitMessage')

    # CA3: sent once, and never again.
    context 'when the gateway answers too late' do
      before { fail_submissions(gateway) { it.to_raise(Net::ReadTimeout) } }

      it 'journals an answer with unknown outcome, and sends it only once' do
        expect { answer }.to raise_error(Faraday::TimeoutError)

        expect(AuditEvent.sole).to have_attributes(
          event_type: 'answer_outcome_unknown',
          ebms_action: EbmsAction::EXECUTE_QUERY_RESPONSE,
          exchange_id: message.exchange_id,
          detail: a_string_including('Net::ReadTimeout'),
          message_id: nil,
          regrep_body: decoded_payload(gateway_body),
        )
        expect(submit_requests).to have_been_made.once
      end
    end

    # CA4.
    context 'when the connection is reset once the request was written' do
      before { fail_submissions(gateway) { it.to_raise(Errno::ECONNRESET) } }

      it 'journals an answer with unknown outcome' do
        expect { answer }.to raise_error(Faraday::ConnectionFailed)

        expect(AuditEvent.pluck(:event_type)).to eq(%w[answer_outcome_unknown])
      end
    end

    # CA5: a 200 is the gateway having answered, with what we cannot read.
    context 'when the gateway answers something we cannot read' do
      before { fail_submissions(gateway) { it.to_return(body: 'pas une enveloppe <') } }

      it 'journals an answer with unknown outcome' do
        expect { answer }.to raise_error(UnreadableMessageError)

        expect(AuditEvent.sole).to have_attributes(
          event_type: 'answer_outcome_unknown', detail: I18n.t('parsers.plugin_unreadable'),
        )
      end
    end

    # CA8: every column a line of an answer not delivered carries.
    context 'when what France was answering was a refusal' do
      let(:message) { unserved_request }

      before { fail_submissions(gateway) { it.to_raise(Net::ReadTimeout) } }

      it 'journals the code the refusal carried, under the action of an exception' do
        expect { answer }.to raise_error(Faraday::TimeoutError)

        expect(AuditEvent.sole).to have_attributes(
          event_type: 'answer_outcome_unknown',
          ebms_action: EbmsAction::EXCEPTION_RESPONSE,
          edm_error_code: 'EDM:ERR:0004',
          conversation_id: message.conversation_id,
          exchange_id: message.exchange_id,
          request_id: message.body.request_id,
          country_code: 'FR',
          message_id: nil,
          evidence_digest: nil,
          regrep_mime_type: EbmsHeaderBuilder::REGREP_MIME_TYPE,
          regrep_body: decoded_payload(gateway_body),
          ebms_header: be_present,
        )
      end
    end
  end

  # The boundary `submit` documents, and which nothing else holds: a body that
  # could not be built is not the gateway turning our answer away, and a line
  # saying it was would send an auditor looking at a gateway that was never
  # asked.
  describe 'an envelope that cannot be rendered at all' do
    before do
      envelope = instance_double(OutgoingEnvelopeBuilder)
      allow(envelope).to receive(:render).and_raise(UnreadableMessageError, 'enveloppe irrendue')
      allow(OutgoingEnvelopeBuilder).to receive(:new).and_return(envelope)
    end

    it 'journals nothing, the gateway never having been asked' do
      expect { answer }.to raise_error(UnreadableMessageError)

      expect(AuditEvent.count).to eq(0)
      expect(gateway).not_to have_received(:submit)
    end
  end

  # The failure of the submission, and not of the answer as a whole: an answer
  # the gateway took has its own line, and a second one would have an auditor
  # count one answer twice.
  it 'writes no line for an answer the gateway did take' do
    answer

    expect(AuditEvent.where(event_type: %w[answer_not_sent answer_outcome_unknown])).to be_empty
  end

  # Counting the interval is the first thing the provider side asks of an
  # arriving message, and the answer can be unreadable. It reaches the same net
  # as any other unreadable field, rather than escaping as an exception nobody
  # answers.
  describe 'a request whose timestamp cannot be read' do
    let(:message) do
      document = Nokogiri::XML(real_envelope('requete'))
      document.xpath('//*[local-name()="Timestamp"]').first.content = ''

      RetrievedMessageParser.new(document.to_xml)
    end

    it 'answers EDM:ERR:0003 rather than raising' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0003')
    end
  end

  # A strict inequality: the instant the interval runs out is still inside it.
  describe 'a request sitting exactly on the interval France gives itself' do
    before { travel_to(message.sent_at + Settings.provider_timeout) }

    it 'still serves the evidence' do
      answer

      expect(status_of(submitted)).to end_with('Success')
    end
  end

  # The version travels twice, and no rule says the two must agree: each is
  # pinned to the same literal on its own — R-EDM-ebMS-038 for the header
  # property, R-EDM-REQ-C001 for the body slot — so they agree by transitivity,
  # and a header saying otherwise is a message no reading can reconcile.
  describe 'a request whose header contradicts its body on the version' do
    let(:message) do
      RetrievedMessageParser.new(real_envelope('requete').sub(EdmSpecification.preferred.identifier, 'oots-edm:v1.0'))
    end

    it 'answers EDM:ERR:0003 naming the ebMS rule' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0003')
      expect(detail_of(submitted)).to eq('R-EDM-ebMS-038')
    end
  end

  # R-EDM-ebMS-019 makes the property mandatory, where -038 fixes its value: two
  # rules, two details on the wire, and a correspondent who omitted the property
  # is not one who declared the wrong version.
  describe 'a request whose header omits the version altogether' do
    # Removed as a node and not by a substitution: the prefix a gateway binds to
    # the ebMS namespace is its own, so only an XPath bound by URI finds the
    # property — and `remove` raises if it ever stops being there, where a regex
    # that matched nothing would leave the test passing on an intact envelope.
    let(:message) do
      envelope = Nokogiri::XML(real_envelope('requete'))
      envelope.at_xpath("//eb:Property[@name='SpecificationId']", OotsNamespaces::NAMESPACES).remove

      RetrievedMessageParser.new(envelope.to_xml)
    end

    it 'answers EDM:ERR:0003 naming the rule that requires the property' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0003')
      expect(detail_of(submitted)).to eq('R-EDM-ebMS-019')
    end
  end

  # `R-EDM-ebMS-017` and `-037` are both FATAL, and both are asked of the
  # document rather than of a party: they bind whoever emits. France answering
  # under an identifier a correspondent malformed breaks them on France's side,
  # the answer reusing what the request carried — and nothing conformant can say
  # so back, chapter 4.4 having every message of one exchange reuse its
  # `ExchangeId`. So the refusal is silent, and the journal holds it alone.
  describe 'a request whose ebMS identifiers are not UUIDs' do
    # What `IncomingMessage::Process` has already done by the time a handler
    # runs: the arrival is journalled and the exchange is open, malformed
    # identifier and all — an exchange a correspondent malformed must stay
    # recorded.
    let(:opened) do
      create(:exchange, incoming: true, exchange_id: message.exchange_id,
        conversation_id: message.conversation_id, procedure_code: '00', country_code: 'FI')
    end

    before { opened }

    context "when it is the exchange's" do
      let(:message) { request_with(:exchange_id, 'pas-un-uuid') }

      it 'submits nothing to the gateway' do
        expect { answer }.to raise_error(UnreadableMessageError, /pas-un-uuid/)
        expect(gateway).not_to have_received(:submit)
      end

      # The malformed value in its own column, and the fields read off the
      # exchange rather than off the request: `refuse_malformed` runs before the
      # body is touched, so the row it writes can only come from the one
      # `OpenExchange` opened.
      it 'journals the refusal, naming the rule it broke' do
        expect { answer }.to raise_error(UnreadableMessageError)

        expect(AuditEvent.last).to have_attributes(
          event_type: 'request_refused',
          exchange_id: 'pas-un-uuid',
          conversation_id: message.conversation_id,
          procedure_code: '00',
          country_code: 'FI',
          evidence_requester_id: opened.evidence_requester_id,
          detail: include('R-EDM-ebMS-037'),
        )
      end
    end

    context "when it is the conversation's" do
      let(:message) { request_with(:conversation_id, 'ni-celui-ci') }

      it 'submits nothing to the gateway' do
        expect { answer }.to raise_error(UnreadableMessageError, /ni-celui-ci/)
        expect(gateway).not_to have_received(:submit)
      end

      it 'journals the refusal, naming the rule it broke' do
        expect { answer }.to raise_error(UnreadableMessageError)

        expect(AuditEvent.last).to have_attributes(
          event_type: 'request_refused',
          exchange_id: message.exchange_id,
          conversation_id: 'ni-celui-ci',
          detail: include('R-EDM-ebMS-017'),
        )
      end
    end

    # CA9 of OOTS-200. `R-EDM-ebMS-037` is a rule of the 2.0.1 tag alone: on the
    # 1.2 line the header carries no `ExchangeId` at all, France mints one for
    # itself, and there is nothing a correspondent could have malformed.
    context 'when the request arrives on the 1.2 line, which names no exchange' do
      let(:message) { earlier_line_envelope }
      let(:opened) do
        create(:exchange, :legacy_line, incoming: true, conversation_id: message.conversation_id,
          request_id: message.body.request_id, procedure_code: '00', country_code: 'FI')
      end

      it 'answers rather than refusing what that line does not carry' do
        expect { answer }.not_to raise_error
        expect(gateway).to have_received(:submit)
        expect(AuditEvent.where(event_type: 'request_refused')).to be_empty
      end
    end

    # One refusal and not two: the first identifier the header presents settles
    # it, which is also the lower of the two rule numbers. Pinned rather than
    # left open, so that a reader of the journal knows which of the two a line
    # names when both were wrong.
    context 'when both are malformed' do
      let(:message) do
        document = Nokogiri::XML(real_envelope('requete'))
        replace(document, IDENTIFIER_PATHS[:conversation_id], 'ni-lui')
        replace(document, IDENTIFIER_PATHS[:exchange_id], 'ni-lautre')

        RetrievedMessageParser.new(document.to_xml)
      end

      it 'refuses once, on the conversation identifier' do
        expect { answer }.to raise_error(UnreadableMessageError)

        expect(AuditEvent.where(event_type: 'request_refused').pluck(:detail))
          .to contain_exactly(include('R-EDM-ebMS-017'))
      end
    end

    # Values close enough to a UUID to pass a lax reading of the rule: a group one
    # digit short, a digit that is not hexadecimal, and a valid one preceded by
    # a line of its own.
    #
    # The third pins the anchors of `Exchange::UUID`. Ruby's `^`/`$` match at line
    # boundaries and not at the ends of the string, so a pattern written that way
    # accepts this value — and trimming cannot help, the break being inside it
    # where neither `strip` nor `normalize-space` reaches. The refusal here reads
    # the constant through `match?`, which nothing guards; only its use in
    # `validates` is, Rails rejecting a multiline-anchored pattern outright.
    %W[1647038b-7eaf-4711-b738-d5d83f96fa7 1647038b-7eaf-4711-b738-d5d83f96fazb
       pas-un-uuid\n1647038b-7eaf-4711-b738-d5d83f96fa7b].each do |near_miss|
      context "when it only looks like a UUID (#{near_miss.inspect})" do
        let(:message) { request_with(:exchange_id, near_miss) }

        it 'refuses it too' do
          expect { answer }.to raise_error(UnreadableMessageError)
          expect(gateway).not_to have_received(:submit)
        end
      end
    end

    # No exchange at all to hang the refusal on. `IncomingMessage::Process` opens
    # one before dispatching, so this does not arise today — but nothing in the
    # code compels it, exactly as `unknown_exchange` says of the settling path.
    # What the journal must never lose is the refused value itself, and the
    # reason carries it whether or not a row does.
    context 'when no exchange was opened at all' do
      let(:message) { request_with(:exchange_id, 'pas-un-uuid') }
      let(:opened) { nil }

      it 'still journals the refusal, with the malformed value in its reason' do
        expect { answer }.to raise_error(UnreadableMessageError)

        expect(gateway).not_to have_received(:submit)
        expect(AuditEvent.last).to have_attributes(
          event_type: 'request_refused',
          detail: include('R-EDM-ebMS-037').and(include('pas-un-uuid')),
        )
      end
    end
  end

  # The mirror of the block above, and the case that says the refusal is not
  # merely strict but *right*: both rules compare what they constrain through
  # `normalize-space()`, so a correspondent whose gateway indents its header
  # sends an identifier the rules accept. Refusing it would drop a conformant
  # request in silence — the very failure this ticket exists to prevent, turned
  # around.
  # Both identifiers, and not just one: they are read through the same helper, so
  # a spec covering `ExchangeId` alone would let `eb:ConversationId` quietly lose
  # its normalisation.
  {
    exchange_id: ['//eb:Property[@name="ExchangeId"]', '1647038b-7eaf-4711-b738-d5d83f96fa7b'],
    conversation_id: ['//eb:ConversationId', '1589c463-ccb7-4c0e-8044-c7198d844c16'],
  }.each do |identifier, (submitted_path, expected)|
    describe "a request whose #{identifier} is valid but surrounded by whitespace" do
      let(:message) { request_with(identifier, "\n      #{expected}\n    ") }

      before { create(:exchange, incoming: true, exchange_id: message.exchange_id) }

      it 'answers it, and answers under the trimmed identifier' do
        answer

        submitted = Nokogiri::XML(gateway_body).at_xpath(submitted_path, OotsNamespaces::NAMESPACES)

        expect(submitted.text).to eq(expected)
      end
    end
  end

  # The first step of the chain: a 2.0 request carrying no `ExchangeId` names
  # no exchange to answer under, and `IncomingMessage::OpenExchange` has opened
  # none for it.
  describe 'a request whose ebMS identifiers are missing altogether' do
    let(:message) { envelope_without('requete', IDENTIFIER_PATHS[:exchange_id]) }

    it 'refuses it rather than answering under an identifier it does not have' do
      expect { answer }.to raise_error(UnreadableMessageError,
        I18n.t('interactors.evidence_provision.reject_unidentified_request.unidentified'))
      expect(gateway).not_to have_received(:submit)
    end

    # CA7 of OOTS-254: no exchange, so no identifier to journal the refusal
    # under.
    it 'journals the refusal under no exchange' do
      suppress(UnreadableMessageError) { answer }

      expect(AuditEvent.sole).to have_attributes(event_type: 'request_refused', exchange_id: nil,
        conversation_id: nil, procedure_code: '00')
    end
  end

  describe 'a request whose requester cannot be read' do
    let(:message) { envelope_with_body('requete') { |body| body.gsub('>ER<', '>IP<') } }

    # No requester means no final recipient: an answer would be addressed to
    # nobody. The failure has to propagate rather than produce such a message.
    it 'gives up rather than answering nobody' do
      expect { answer }.to raise_error(UnreadableMessageError, /ER/)
      expect(gateway).not_to have_received(:submit)
    end
  end

  # The received request opened its exchange: swallowed here, the failure would
  # leave it pending a sequel that is never coming, and it is `Process` that
  # settles it on seeing the error come back up.
  it 'lets a failure to submit the answer surface' do
    allow(gateway).to receive(:submit).and_raise(connection_refused)

    expect { answer }.to raise_error(Faraday::ConnectionFailed)
  end

  it 'answers under the exchange identifier it received' do
    answer

    exchange = Nokogiri::XML(gateway_body).at_xpath('//eb:Property[@name="ExchangeId"]', OotsNamespaces::NAMESPACES)

    expect(exchange.text).to eq(message.exchange_id)
  end

  # The mirror of the block above, on the body rather than on the header.
  # `R-EDM-REQ-C012`, `C092`, `C108` and `C109` judge what an `EDM:ERR:0003`
  # would have to copy back to name the requester at all — its scheme, its name
  # and the language of that name — and `R-EDM-ERR-C010`, `C027`, `C028` and
  # `C029` are FATAL on each of them. Refusing a value by signing a message that
  # carries it is not a refusal, so nothing goes back and the journal holds the
  # decision alone.
  describe 'a request whose requesting agent no answer could name' do
    # The exchange as `IncomingMessage::OpenExchange` really leaves it for these
    # requests, and not as the block above leaves it for a malformed header:
    # that step reads the country and the requester through `request.requester`,
    # inside a `readable` that swallows exactly this failure, so both identity
    # columns stay empty there.
    let(:opened) do
      create(:exchange, incoming: true, exchange_id: message.exchange_id,
        conversation_id: message.conversation_id, procedure_code: '00',
        country_code: nil, evidence_requester_id: nil)
    end

    before { opened }

    {
      'R-EDM-REQ-C109' => ['<sdg:Name lang="FR">', '<sdg:Name>'],
      'R-EDM-REQ-C108' => ['<sdg:Name lang="FR">', '<sdg:Name lang="fr">'],
      'R-EDM-REQ-C012' => ['EAS:0009', 'EAS:9999'],
      # Measured in the answer too, by `R-EDM-ERR-C027`, which is why the walk
      # over the request's wordings leaves the names of this agent alone: it is
      # here, where the requester is read, that they are refused. Written as an
      # empty name set before the one the request carries, so that the
      # substitution stays free of any accent: the body is decoded as bytes, and
      # a pattern carrying one would meet a string Ruby holds as `BINARY`.
      'R-EDM-REQ-C092' => ['<sdg:Name lang="FR">', '<sdg:Name lang="FR"></sdg:Name><sdg:Name lang="FR">'],
      # `C011` asserts the attribute's presence, so it is removed rather than
      # given another value — and the identifier itself stays readable, which is
      # what lets the journal keep it past the refusal.
      'R-EDM-REQ-C011' => [' schemeID="urn:cef.eu:names:identifier:EAS:0009"', ''],
    }.each do |rule, (written, instead)|
      context "when it breaks #{rule}" do
        let(:message) { request_whose_requester_agent(written, instead) }

        it 'submits nothing at all to the gateway' do
          expect { answer }.to raise_error(UnreadableMessageError)
          expect(gateway).not_to have_received(:submit)
        end

        # And the journal keeps who sent it all the same, read past the failure:
        # the identifier and the country are declared before the name and its
        # language, so a request refused on either still says whom to go and
        # ask. Nothing of this is echoed anywhere — an `AuditEvent` is not a
        # message — and `docs/journal_des_echanges.md` holds that a refusal
        # whose reason is known and unrecorded cannot be justified afterwards.
        it 'journals the refusal, naming the rule it broke and who sent it' do
          expect { answer }.to raise_error(UnreadableMessageError)

          expect(AuditEvent.last).to have_attributes(
            event_type: 'request_refused',
            exchange_id: message.exchange_id,
            conversation_id: message.conversation_id,
            procedure_code: '00',
            country_code: 'FR',
            evidence_requester_id: '00000000000002',
            detail: include(rule),
          )
        end
      end
    end

    # The one refusal of the family whose two columns part company: an agent
    # carrying no `sdg:Identifier` at all is still the requester, and still
    # declares its country — the journal keeps what it could read and leaves the
    # rest empty, rather than losing the address with the identifier.
    context 'when the requesting agent carries no sdg:Identifier at all' do
      let(:message) { envelope_with_requester_agent { |agent| agent.sub(%r{<sdg:Identifier.*?</sdg:Identifier>}m, '') } }

      it 'submits nothing at all to the gateway' do
        expect { answer }.to raise_error(UnreadableMessageError)
        expect(gateway).not_to have_received(:submit)
      end

      it 'journals the refusal under the chapter, with the country and no requester' do
        expect { answer }.to raise_error(UnreadableMessageError)

        expect(AuditEvent.last).to have_attributes(
          event_type: 'request_refused', evidence_requester_id: nil, country_code: 'FR',
          detail: include(AgentConformance::AGENT_IDENTIFIER_REQUIRED),
        )
      end
    end

    # The furthest a refusal of this family goes: `R-EDM-REQ-S001` and `S002`
    # fire before the body is a request at all, so there is no agent to read
    # past the failure and not even a slot to look in. The journal still has to
    # name the rule — `docs/journal_des_echanges.md` holds that a refusal whose
    # reason is known and unrecorded cannot be justified afterwards — and it is
    # the only place that will ever say why this message got no answer.
    {
      'a body whose root is not a QueryRequest' => ['R-EDM-REQ-S001', 'query:QueryResponse'],
      'a QueryRequest of another namespace' => ['R-EDM-REQ-S002', nil],
    }.each do |wording, (rule, root)|
      context "when it carries #{wording}" do
        let(:message) do
          envelope_with_body('requete') do |body|
            root.nil? ? body.sub('urn:oasis:names:tc:ebxml-regrep:xsd:query:4.0', 'urn:example:query') : body.gsub('query:QueryRequest', root)
          end
        end

        it 'submits nothing at all to the gateway' do
          expect { answer }.to raise_error(UnreadableMessageError)
          expect(gateway).not_to have_received(:submit)
        end

        it 'journals the refusal, naming the rule, with nothing else to declare' do
          expect { answer }.to raise_error(UnreadableMessageError)

          expect(AuditEvent.last).to have_attributes(
            event_type: 'request_refused', evidence_requester_id: nil, detail: include(rule),
          )
        end
      end
    end

    # The refusals of this family that declare nothing at all: `R-EDM-REQ-C074`
    # counts the agents classified `ER` and `S012` the slot that carries them,
    # and a count that fails leaves no identifier and no address to read past
    # the failure — with none there is nobody, with two no rule says which. The
    # journal says so rather than guessing, and still names the exchange, the
    # procedure and the rule.
    {
      'no agent classified ER at all' => ['R-EDM-REQ-C074', :request_without_a_requester],
      'two agents classified ER' => ['R-EDM-REQ-C074', :request_with_a_second_requester],
      'no EvidenceRequester slot at all' => ['R-EDM-REQ-S012', :request_without_the_requester_slot],
      'no agent in the collection at all' => ['R-EDM-REQ-S039', :request_without_any_agent],
    }.each do |carrying, (rule, building)|
      context "when the request carries #{carrying}" do
        let(:message) { send(building) }

        it 'submits nothing at all to the gateway' do
          expect { answer }.to raise_error(UnreadableMessageError)
          expect(gateway).not_to have_received(:submit)
        end

        it "journals the refusal under #{rule}, with no requester and no country" do
          expect { answer }.to raise_error(UnreadableMessageError)

          expect(AuditEvent.last).to have_attributes(
            event_type: 'request_refused', evidence_requester_id: nil, country_code: nil,
            exchange_id: message.exchange_id, detail: include(rule),
          )
        end
      end
    end
  end

  # `R-EDM-REQ-C074` compares the classification raw, where `C073` normalises: a
  # second agent classified ` ER ` is not a second requester but one of the
  # agents the requester is not, and `C014` — raw too — refuses it. That refusal
  # does go back, an error response naming none of the agents beside the
  # requester.
  describe 'a request carrying a second agent classified ER with blanks' do
    let(:message) { request_with_a_second_requester(' ER ') }

    it 'is answered with an EDM:ERR:0003 naming R-EDM-REQ-C014, not C074' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0003')
      expect(detail_of(submitted)).to eq('R-EDM-REQ-C014')
    end
  end

  # The slots the chapter counts and nobody counted: `R-EDM-REQ-S007` on
  # `Procedure`, whose absence used to be refused naming no rule at all. An
  # error response copies none of these slots back, so these refusals travel.
  describe 'a request carrying no Procedure slot' do
    let(:message) { request_without_the_procedure_slot }

    it 'is answered with an EDM:ERR:0003 naming the rule that counts the slot' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0003')
      expect(detail_of(submitted)).to eq('R-EDM-REQ-S007')
    end
  end

  # And its counterpart: what a conformant answer *can* carry does go back, so
  # the correspondent learns what was wrong with what it sent. The error
  # response names no address for the requester and describes no evidence
  # subject, so neither refusal would travel inside it.
  {
    'R-EDM-REQ-C073' => ['<sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1>', ''],
    'R-EDM-REQ-C015' => ['<sdg:AdminUnitLevel1>FR<', '<sdg:AdminUnitLevel1>ZZ<'],
  }.each do |rule, (written, instead)|
    describe "a request whose requesting agent breaks #{rule}" do
      let(:message) { request_whose_requester_agent(written, instead) }

      it 'is answered with an EDM:ERR:0003 naming the rule' do
        answer

        expect(status_of(submitted)).to end_with('Failure')
        expect(code_of(submitted)).to eq('EDM:ERR:0003')
        expect(detail_of(submitted)).to eq(rule)
      end

      it 'serves no evidence' do
        answer

        expect(submitted.at_xpath('//sdg:Evidence', SlotReading::NAMESPACES)).to be_nil
      end
    end
  end

  # `R-EDM-REQ-C042` on the identifier of the beneficiary, which the real
  # request does not carry: one is added, under the scheme the message of the
  # rule admits « for testing purposes » and its assertion does not.
  describe 'a request whose beneficiary is identified under eidas2' do
    let(:message) do
      envelope_with_body('requete') do |body|
        body.sub('</sdg:LevelOfAssurance>',
          '</sdg:LevelOfAssurance><sdg:Identifier schemeID="eidas2">FR/DE/A2635542Y</sdg:Identifier>')
      end
    end

    it 'is answered with an EDM:ERR:0003 naming the rule' do
      answer

      expect(code_of(submitted)).to eq('EDM:ERR:0003')
      expect(detail_of(submitted)).to eq('R-EDM-REQ-C042')
    end
  end

  # The agent classified `ER` alone, `Fixtures::REQUESTER_AGENT` saying why.
  def request_whose_requester_agent(written, instead)
    envelope_with_requester_agent { |agent| agent.sub(written, instead) }
  end

  # The three collections that yield no single requester — none classified `ER`,
  # two of them, and no slot at all — and the request missing the slot the
  # chapter counts under `R-EDM-REQ-S007`. The last two are the hand-written
  # fixtures of `incoming/`, which carry exactly these two incompletenesses.
  def request_without_a_requester = envelope_with_body('requete') { |body| body.gsub('>ER<', '>IP<') }

  def request_without_the_requester_slot = RetrievedMessageParser.new(built_envelope('requete.sansRequeteur'))

  # The slot as the RegRep rules require it — a collection declaring its type
  # and carrying an element — and carrying no `sdg:Agent`: what `R-EDM-REQ-S039`
  # refuses, where `C074` would otherwise count the classifications of agents
  # that are not there.
  def request_without_any_agent
    envelope_with_body('requete') do |body|
      body.sub(%r{<rim:Slot name="EvidenceRequester">.*?</rim:Slot>}m) do
        '<rim:Slot name="EvidenceRequester"><rim:SlotValue xsi:type="rim:CollectionValueType" ' \
          'collectionType="urn:oasis:names:tc:ebxml-regrep:CollectionType:Set">' \
          '<rim:Element xsi:type="rim:AnyValueType"/></rim:SlotValue></rim:Slot>'
      end
    end
  end

  def request_without_the_procedure_slot = RetrievedMessageParser.new(built_envelope('requete.sansProcedure'))

  # Added where `with_third_agent` adds one in the parser's own spec: at the end
  # of the collection, so that a reader taking the first would not notice it.
  # Conformant by every other rule, so that what refuses the request is the
  # classification and nothing beside it.
  def request_with_a_second_requester(classification = 'ER')
    agent = <<~XML
      <sdg:Agent>
        <sdg:Identifier schemeID="#{IdentifierScheme::UNREGISTERED_PREFIX}oots">AUTRE</sdg:Identifier>
        <sdg:Name lang="EN">Another requester</sdg:Name>
        <sdg:Address><sdg:AdminUnitLevel1>DE</sdg:AdminUnitLevel1></sdg:Address>
        <sdg:Classification>#{classification}</sdg:Classification>
      </sdg:Agent>
    XML

    envelope_with_body('requete') do |body|
      body.sub(%r{(<rim:Slot name="EvidenceRequester">.*?)(</rim:SlotValue>)}m) do
        "#{Regexp.last_match(1)}<rim:Element xsi:type=\"rim:AnyValueType\">#{agent}</rim:Element>#{Regexp.last_match(2)}"
      end
    end
  end

  def gateway_body
    expect(gateway).to have_received(:submit) { |envelope| return envelope }
  end

  # RG13 of OOTS-200: what a request of the 1.2 line is answered with. Chapter
  # 4.7 §2.6.2 — « The same SpecificationId value MUST be used consistently in
  # both request and response messages belonging to the same evidence exchange »
  # — and a 2.0 response to a 1.2 request would in any case fail at its
  # destination on `R-EDM-RESP-S015`, whose 1.2.5 context is the object of the
  # list and not the package around it.
  describe 'a request arriving on the 1.2 line' do
    let(:message) { earlier_line_envelope }
    let(:header) { Nokogiri::XML(gateway_body) }

    before { create(:exchange, :legacy_line, incoming: true, conversation_id: message.conversation_id) }

    # CA6.
    it 'answers with a response of that line, flat and unclassified' do
      answer

      expect(status_of(submitted)).to end_with('Success')
      expect(specification_of(submitted)).to eq('oots-edm:v1.2')
      expect(submitted.xpath('//rim:RegistryObjectList/rim:RegistryObject', SlotReading::NAMESPACES).size).to eq(1)
      expect(submitted.at_xpath("//rim:RegistryObjectList/rim:RegistryObject/rim:Slot[@name='EvidenceMetadata']",
        SlotReading::NAMESPACES)).to be_present
      expect(submitted.xpath('//rim:Classification', SlotReading::NAMESPACES)).to be_empty
    end

    # CA6 again, on the header: `R-EDM-ebMS-018` counts two properties on that
    # line, and `R-EDM-ebMS-017` has the conversation reused.
    it 'answers under a header of that line, two properties and the conversation received' do
      answer

      properties = header.xpath('//eb:MessageProperties/eb:Property/@name', OotsNamespaces::NAMESPACES).map(&:value)

      expect(properties).to contain_exactly('originalSender', 'finalRecipient')
      expect(header.at_xpath('//eb:CollaborationInfo/eb:ConversationId', OotsNamespaces::NAMESPACES).text)
        .to eq(message.conversation_id)
      expect(submitted.root['requestId']).to eq(message.body.request_id)
    end

    # CA7.
    describe 'for a procedure France serves in deferral' do
      let(:message) { earlier_line_envelope { |body| body.sub('value="00"', 'value="R1"') } }

      it 'announces the evidence for later, on that line' do
        answer

        expect(status_of(submitted)).to end_with('Unavailable')
        expect(specification_of(submitted)).to eq('oots-edm:v1.2')
      end
    end

    # CA8.
    describe 'for a type France does not serve' do
      let(:message) { earlier_line_envelope { |body| body.sub(Fixtures::SERVED_TYPE, Fixtures::UNSERVED_TYPE) } }

      it 'refuses on that line' do
        answer

        expect(code_of(submitted)).to eq('EDM:ERR:0004')
        expect(specification_of(submitted)).to eq('oots-edm:v1.2')
      end
    end
  end

  def specification_of(document)
    document.at_xpath("//rim:Slot[@name='SpecificationIdentifier']//rim:Value", SlotReading::NAMESPACES).text
  end

  # Each identifier addressed by the very path its rule anchors on:
  # `R-EDM-ebMS-017` on the `eb:ConversationId` of the collaboration,
  # `R-EDM-ebMS-037` on the `ExchangeId` message property. Written whole rather
  # than as the element alone, so that what a spec malforms is what the rule
  # reads, and not merely something that shares its name.
  IDENTIFIER_PATHS = {
    conversation_id: '//eb:UserMessage/eb:CollaborationInfo/eb:ConversationId',
    exchange_id: "//eb:UserMessage/eb:MessageProperties/eb:Property[@name='ExchangeId']",
  }.freeze

  # A real request whose header carries the given value for one of the two
  # identifiers, well-formed or not.
  def request_with(identifier, value)
    envelope_where('requete', IDENTIFIER_PATHS.fetch(identifier), value)
  end

  # Forced back to UTF-8: base64 decodes to bytes, and both the parsers and the
  # journal work in text.
  def decoded_payload(envelope)
    Base64.decode64(Nokogiri::XML(envelope).at_xpath('//payload/value').text).force_encoding(Encoding::UTF_8)
  end

  def status_of(document) = document.root['status']

  def available_at_of(document)
    document.at_xpath("//rim:Slot[@name='ResponseAvailableDateTime']//rim:Value", SlotReading::NAMESPACES)&.text
  end

  # The bytes the gateway was handed, read back from the second MIME part the
  # answer carried — never from the file the code was asked to serve.
  def attached_document = document_from(gateway_body)

  # The bytes of the second MIME part, which is the one carrying the evidence.
  def document_from(envelope)
    Base64.decode64(Nokogiri::XML(envelope).xpath('//payload').last.at_xpath('value').text)
  end

  # One answer served through a gateway of its own, so that two of them can be
  # compared: the shared double above records only the first submission it was
  # handed. The real identifier generator, where the rest of the file takes the
  # sequential one, since what tells two documents apart is precisely the
  # identifier drawn for each.
  def served_document
    own_gateway = gateway_accepting_submissions
    serve_through(own_gateway)

    expect(own_gateway).to have_received(:submit) { |envelope| return document_from(envelope) }
  end

  def serve_through(own_gateway)
    described_class.call(message: RetrievedMessageParser.new(real_envelope('requete')),
      exchange: correlated(message), gateway: own_gateway, uuid: UuidGenerator.new, audit_trail: AuditTrail.new)
  end

  # An hour later at every reading, so that no two of them can agree by accident.
  def ticking_clock
    tick = 0

    instance_double(Clock).tap do |clock|
      allow(clock).to receive(:now) { Time.zone.parse(CAPTURED_AT) + (tick += 1).hours }
    end
  end

  def issued_at_of(document)
    document.at_xpath("//rim:Slot[@name='IssueDateTime']//rim:Value", SlotReading::NAMESPACES).text
  end

  # What a reader of the PDF sees, joined into one string: the document is read
  # back through `pdf-reader` rather than searched for bytes, a subset font
  # encoding nothing a plain `include?` on the file could find.
  def text_of(document)
    PDF::Reader.new(StringIO.new(document)).pages.map(&:text).join("\n")
  end

  def subject_family_name_of(document)
    document.at_xpath('//sdg:IsAbout//sdg:FamilyName', SlotReading::NAMESPACES).text
  end

  def requester_identifier_of(document)
    document.at_xpath("//rim:Slot[@name='EvidenceRequester']//sdg:Identifier", SlotReading::NAMESPACES).text
  end

  def evidence_type_of(document)
    document.at_xpath('//sdg:EvidenceTypeClassification', SlotReading::NAMESPACES).text
  end

  # The distribution the answer describes — the document France served, which
  # chapter 4.5.1 §3.5 keeps apart from the ones the request asked for.
  def served_format_of(document)
    document.at_xpath('//sdg:Evidence/sdg:Distribution/sdg:Format', SlotReading::NAMESPACES).text
  end

  def date_of_birth_of(document)
    document.at_xpath('//sdg:IsAbout//sdg:DateOfBirth', SlotReading::NAMESPACES).text
  end

  def eidas_identifier_of(document)
    document.at_xpath('//sdg:IsAbout//sdg:NaturalPerson/sdg:Identifier', SlotReading::NAMESPACES).text
  end

  # The other branch of the `xs:choice`: an organisation carries a
  # `sdg:LegalPersonIdentifier` where a person carries a `sdg:Identifier`.
  def legal_identifier_of(document)
    document.at_xpath('//sdg:IsAbout//sdg:LegalPerson/sdg:LegalPersonIdentifier', SlotReading::NAMESPACES).text
  end

  def request_for(procedure_code)
    envelope_with_body('requete') do |body|
      body.sub(/(<rim:Slot name="Procedure">.*?<rim:Value>)[^<]*/m, "\\1#{procedure_code}")
    end
  end

  def identifier_of(document)
    document.at_xpath("//rim:Slot[@name='EvidenceResponseIdentifier']//rim:Value", SlotReading::NAMESPACES).text
  end

  # « Evidence/Identifier value in EvidenceMetadata Slot (RegRep4) », as chapter
  # 4.8 designates it: the identifier of the document, not of the answer.
  def evidence_identifier_of(document)
    document.at_xpath("//rim:Slot[@name='EvidenceMetadata']//sdg:Evidence/sdg:Identifier",
      SlotReading::NAMESPACES).text
  end

  # The reference the body makes of the attachment, which the ebMS header
  # declares under the same `cid:`.
  def repository_item_ref_of(document)
    document.at_xpath('//rim:RepositoryItemRef/@xlink:href', OotsNamespaces::NAMESPACES).value
  end

  def code_of(document) = exception_of(document)['code']

  def detail_of(document) = exception_of(document)['detail']

  def exception_of(document)
    document.at_xpath('//rs:Exception', 'rs' => 'urn:oasis:names:tc:ebxml-regrep:xsd:rs:4.0')
  end
  # The bridge between answering another member state and closing the exchange
  # opened on receiving its request. Without it, an answer goes out and the
  # exchange stays pending a sequel that is never coming.
  describe 'the exchange France opened on receiving the request' do
    before { create(:exchange, incoming: true, exchange_id: message.exchange_id, country_code: nil) }

    it 'is delivered once the evidence has gone out' do
      answer

      expect(Exchange.sole).to have_attributes(status: 'delivered')
    end

    # A refusal settles the exchange as surely as an answer does: what the
    # correspondent is owed has gone out either way, and an exchange left
    # pending would claim a sequel that is never coming.
    context 'when France refuses what was asked' do
      let(:message) { unserved_request }

      it 'fails under the code France answered with' do
        answer

        expect(Exchange.sole).to have_attributes(status: 'failed', edm_error_code: 'EDM:ERR:0004')
      end
    end
  end

  # The same identifier can name an exchange France opened by asking: settling
  # it here would call it delivered, and the response it is really waiting for
  # would no longer settle it.
  it 'leaves alone an exchange France opened by asking' do
    create(:exchange, exchange_id: message.exchange_id, incoming: false)
    allow(Rails.logger).to receive(:warn)

    answer

    expect(Exchange.sole).to have_attributes(status: 'pending')
  end

  # `IncomingMessage::Process` always opens one, but nothing compels it: the
  # answer goes out all the same, and says so rather than letting it slip.
  # Named by the conversation, which every message carries on both lines.
  it 'answers all the same when no exchange bears the identifier received' do
    expect(Rails.logger).to receive(:warn).with(/#{message.conversation_id}/)

    expect(answer).to be_a_success
  end

  # RG9 of OOTS-329: every answer copies the request's corners back swapped, so
  # one missing its value or its `type` leaves the answer without an address.
  describe 'a request whose header leaves the answer without an address' do
    let(:opened) do
      create(:exchange, incoming: true, exchange_id: message.exchange_id,
        conversation_id: message.conversation_id, procedure_code: '00', country_code: 'FI')
    end

    let(:captured) { RetrievedMessageParser.new(real_envelope('requete')) }

    before { opened }

    {
      'an originalSender absent' => ['originalSender', { id: nil, type: nil }, 'valeur'],
      'an originalSender empty' => ['originalSender', { id: '', type: 'urn:cef.eu:names:identifier:EAS:0208' }, 'valeur'],
      'a finalRecipient without type' => ['finalRecipient', { id: '13000247900016', type: nil }, 'type'],
      'a finalRecipient whose type is empty' => ['finalRecipient', { id: '13000247900016', type: '' }, 'type'],
    }.each do |case_name, (property, corner, part)|
      context "with #{case_name}" do
        let(:message) { readdressed(captured, property, **corner) }

        it 'submits nothing to the gateway' do
          expect { answer }.to raise_error(UnreadableMessageError)
          expect(gateway).not_to have_received(:submit)
        end

        it 'journals the refusal, naming the property and what it lacks' do
          expect { answer }.to raise_error(UnreadableMessageError)

          expect(AuditEvent.last).to have_attributes(
            event_type: 'request_refused', exchange_id: message.exchange_id, country_code: 'FI',
            detail: include(property).and(include("pas de #{part}")),
          )
        end
      end
    end
  end
end
