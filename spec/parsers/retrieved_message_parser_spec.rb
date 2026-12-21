require 'rails_helper'

# Read against envelopes captured from a real Domibus, not against ones written
# by hand: see `spec/fixtures/README.md` for why that distinction matters here.
RSpec.describe RetrievedMessageParser do
  describe 'an incoming request' do
    subject(:message) { described_class.new(real_envelope('request')) }

    it 'reads the ebMS action' do
      expect(message.action).to eq(EbmsAction::EXECUTE_QUERY_REQUEST)
    end

    # Against the literal values the envelope carries, and never against each
    # other: chapter 4.4 keeps the two apart, and the header puts them in two
    # different places — the conversation in `eb:CollaborationInfo`, the
    # exchange in a `eb:MessageProperties` property. Reading one where the other
    # stands is the mistake this repository just spent a branch correcting, and
    # only a fixed value catches it.
    it 'reads the conversation the exchange belongs to' do
      expect(message.conversation_id).to eq('1589c463-ccb7-4c0e-8044-c7198d844c16')
    end

    it 'reads the exchange the message is one of' do
      expect(message.exchange_id).to eq('1647038b-7eaf-4711-b738-d5d83f96fa7b')
    end

    # The two corners every answer copies back swapped, value and `type`.
    it 'reads the original sender and the final recipient of the header' do
      expect([message.original_sender.id, message.original_sender.type_id])
        .to eq(['00000000000002', 'urn:cef.eu:names:identifier:EAS:0009'])
      expect([message.final_recipient.id, message.final_recipient.type_id])
        .to eq(['blue_gw', 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:oots'])
    end

    it 'reads an absent corner as an identity with neither value nor type' do
      absent = readdressed(message, 'originalSender', id: nil, type: nil).original_sender

      expect([absent.id, absent.type_id]).to eq([nil, nil])
    end

    # `R-ebMS_ebMS-05` to `-08` compare without `normalize-space()`.
    it 'reads a corner as it is written, surrounding whitespace included' do
      padded = readdressed(message, 'finalRecipient', id: ' blue_gw ', type: 'urn:x').final_recipient

      expect(padded.id).to eq(' blue_gw ')
    end

    it 'reads the sender, which is where the answer goes' do
      expect(message.sender).to be_a(AccessPoint).and(be_valid)
    end

    it 'reads the identifier of the sending party alone' do
      expect(message.sender_party_id).to eq('blue_gw')
    end

    # Chapter 3.6.3 §3.6 writes the LCM access point under two types, so the
    # type is not compared; none at all is the limit case.
    it 'reads the identifier of the sending party with no type, trimmed' do
      untyped = described_class.new(real_envelope('request').sub(
        %r{<(\w+:)?PartyId type="[^"]*">blue_gw</(\w+:)?PartyId>}, '<\\1PartyId> CS-LCM-AP </\\2PartyId>'
      ))

      expect(untyped.sender_party_id).to eq('CS-LCM-AP')
    end

    it 'reads no identifier of the sending party where the header names none' do
      anonymous = described_class.new(real_envelope('request').sub(%r{<(\w+:)?From>.*?</(\w+:)?From>}m, ''))

      expect(anonymous.sender_party_id).to be_nil
    end

    # Chapter 4.8 asks the log for « MIME type and full content of first MIME
    # part », and `retention_downloaded="0"` gives it one chance to take them.
    it 'reads the first MIME part, type as declared and bytes as sent' do
      expect(message.first_part).to have_attributes(
        mime_type: 'application/x-ebrs+xml',
        content: a_string_including('QueryRequest'),
      )
    end

    # Serialised on its own, the element would lose the namespace declarations
    # it inherits from the envelope; the copy must read back as XML.
    it 'reads the ebMS header whole, readable on its own' do
      header = Nokogiri::XML(message.ebms_header, &:strict)

      expect(header.root.name).to eq('Messaging')
      expect(header.root.namespace.href).to eq(OotsNamespaces::NAMESPACES.fetch('eb'))
      expect(message.ebms_header).to include('1647038b-7eaf-4711-b738-d5d83f96fa7b')
    end

    it 'hands the body to the request parser' do
      expect(message.body).to be_a(EvidenceRequestParser)
    end

    # The origin a timeout of chapter 4.4 is counted from, and the only clock
    # both sides share: our own reception says when we took the message in hand.
    it 'reads the instant the sending gateway stamped' do
      expect(message.sent_at).to eq(Time.zone.parse('2026-08-11T09:22:22.000Z'))
    end
  end

  describe 'an incoming response with evidence' do
    subject(:message) { described_class.new(real_envelope('responseWithAttachment')) }

    it 'hands the body to the response parser' do
      expect(message.body).to be_a(EvidenceResponseParser)
    end

    it 'decodes the evidence, which is a PDF' do
      expect(message.evidence(EvidenceType::PDF).content).to start_with('%PDF')
    end

    # Chapter 4.8 asks the response flow for « MIME type and MIME content
    # identifier » of evidence referenced by a `rim:RepositoryItemRef`. The
    # reference is the `href` of the `eb:PartInfo`, and the body points at the
    # very same `cid:`.
    it 'names the part that carried it, as the header declared it' do
      expect(message.evidence(EvidenceType::PDF)).to have_attributes(
        mime_type: 'application/pdf',
        content_id: 'cid:802edbd4-fdfb-4345-84bd-0b7f17549075@pdf.oots.fr',
      )
    end
  end

  # Chapter 4.7 §5 gives each `RegistryObject` its own MIME part: a response may
  # carry several, and each is found by its type.
  describe 'a response carrying evidence in several formats' do
    subject(:message) do
      envelope_with_evidence_parts(
        MimePart.new(mime_type: EvidenceType::PDF, content_id: 'cid:attestation@oots.fr', content: "%PDF-1.4\n".b),
        MimePart.new(mime_type: 'application/json', content_id: 'cid:statut@oots.fr', content: '{"inscrit":true}'),
      )
    end

    it 'finds the part of each type' do
      expect(message.evidence('application/json'))
        .to have_attributes(content_id: 'cid:statut@oots.fr', content: '{"inscrit":true}')
      expect(message.evidence(EvidenceType::PDF)).to have_attributes(content_id: 'cid:attestation@oots.fr')
    end

    it 'says which formats it carries' do
      expect(message).to be_carries_evidence('application/json')
      expect(message).not_to be_carries_evidence('application/xml')
    end

    it 'refuses a type it does not carry' do
      expect { message.evidence('application/xml') }.to raise_error(UnreadableMessageError, %r{application/xml})
    end

    it 'takes the first evidence part declared, and never the RegRep body' do
      expect(message.first_evidence).to have_attributes(mime_type: EvidenceType::PDF)
    end

    it 'takes no evidence part from an envelope declaring none' do
      expect(described_class.new(real_envelope('objectNotFoundError')).first_evidence).to be_nil
    end
  end

  # Read on the body and on the envelope together: chapter 4.7 §5 has an empty
  # list add no part to the RegRep document.
  describe 'a response saying that no evidence matches' do
    it 'is recognised by an empty list and no part beside the document' do
      expect(response_matching_nothing).to be_reports_no_evidence
    end

    it 'is not a response carrying evidence' do
      expect(described_class.new(real_envelope('responseWithAttachment'))).not_to be_reports_no_evidence
    end

    it 'is not a response whose list names evidence the envelope does not carry' do
      missing = described_class.new(without_evidence(real_envelope('responseWithAttachment')))

      expect(missing).not_to be_reports_no_evidence
    end

    it 'is not an empty list the envelope still declares a part beside' do
      emptied = envelope_with_body('responseWithAttachment') do |body|
        with_emptied_list(body, '/query:QueryResponse/rim:RegistryObjectList')
      end

      expect(emptied).not_to be_reports_no_evidence
    end
  end

  describe 'an incoming error' do
    subject(:message) { described_class.new(real_envelope('objectNotFoundError')) }

    it 'hands the body to the error parser' do
      expect(message.body).to be_a(ErrorResponseParser)
    end

    it 'reads the EDM code, the invariant of the exchange' do
      expect(message.body.code).to eq('EDM:ERR:0004')
    end
  end

  describe 'what it refuses' do
    it 'refuses an envelope that is not XML' do
      expect { described_class.new('pas du xml <') }
        .to raise_error(UnreadableMessageError, /Enveloppe SOAP illisible/)
    end

    it 'refuses an envelope with no ebMS header' do
      expect { described_class.new('<soap:Envelope xmlns:soap="http://www.w3.org/2003/05/soap-envelope"/>') }
        .to raise_error(UnreadableMessageError, /Pas d'entête ebMS/)
    end

    # Without it there is no counting the interval of chapter 4.4, and a request
    # answered as though it were fresh is what that interval exists to prevent.
    it 'refuses an envelope whose timestamp it cannot read' do
      document = Nokogiri::XML(real_envelope('request'))
      document.xpath('//*[local-name()="Timestamp"]').first.content = ''

      expect { described_class.new(document.to_xml).sent_at }
        .to raise_error(UnreadableMessageError, /Horodatage illisible/)
    end

    it 'refuses an action it does not know, rather than guessing' do
      unknown = real_envelope('request').sub('ExecuteQueryRequest', 'SomethingElse')

      expect { described_class.new(unknown).body }
        .to raise_error(UnreadableMessageError, /Action ebMS inconnue/)
    end
  end

  # The prefix bound to the ebMS namespace differs from one Domibus response to
  # another — `ns3:` here, `ns5:` there — and one envelope binds `ns5:` to two
  # different namespaces at once. Reading by URI is the only thing that holds.
  it 'reads a header whose namespace prefix differs from the usual one' do
    renamed = real_envelope('request').gsub('ns5:', 'nsX:').gsub('xmlns:ns5=', 'xmlns:nsX=')

    expect(described_class.new(renamed).action).to eq(EbmsAction::EXECUTE_QUERY_REQUEST)
  end

  # `R-EDM-REQ-C073` and its counterpart for the response require an address on
  # the agent classified `EP`, and require nothing of it but the country: that is
  # where the country the response came from is read.
  it 'reads the country the provider answered from' do
    message = described_class.new(real_envelope('responseWithAttachment'))

    expect(message.body.provider_country).to eq('FR')
  end

  # By position and not by type. On a response `R-EDM-ebMS-032` asks for the
  # RegRep document first at warning severity only, so a correspondent can put
  # something else there and break no fatal rule: recording what they declared
  # is what makes the discrepancy visible, and correcting it would hide it.
  describe 'a message whose first part declares another type' do
    subject(:message) do
      described_class.new(real_envelope('request').sub('application/x-ebrs+xml', 'application/pdf'))
    end

    it 'reads it as declared' do
      expect(message.first_part.mime_type).to eq('application/pdf')
      expect(message.first_part.content).to include('QueryRequest')
    end
  end

  describe 'a message that declares no part at all' do
    subject(:message) { envelope_without('request', '//eb:PayloadInfo/eb:PartInfo') }

    it 'refuses rather than invent one' do
      expect { message.first_part }.to raise_error(UnreadableMessageError, /aucune partie MIME/)
    end
  end

  describe 'a message announcing a part it does not carry' do
    subject(:message) { envelope_without('request', '//ws:retrieveMessageResponse/payload') }

    it 'refuses rather than hand back nothing' do
      expect { message.first_part }.to raise_error(UnreadableMessageError, /annoncée mais absente/)
    end
  end

  # `attribute` resolves a missing attribute to nil, so an unguarded lookup would
  # compare nil to nil and match the first payload that declares no identifier —
  # handing back another part's bytes as if they were the one announced. In an
  # evidentiary log a plausible wrong value is worse than none: the absence shows,
  # the error does not.
  describe 'a message whose first part announces no payload at all' do
    subject(:message) do
      document = Nokogiri::XML(real_envelope('request'))
      document.at_xpath('//eb:PayloadInfo/eb:PartInfo', OotsNamespaces::NAMESPACES).remove_attribute('href')
      document.at_xpath('//ws:retrieveMessageResponse/payload', OotsNamespaces::NAMESPACES)
        .remove_attribute('payloadId')

      described_class.new(document.to_xml)
    end

    it 'refuses rather than hand back whichever payload declares no identifier' do
      expect { message.first_part }.to raise_error(UnreadableMessageError, /ne désigne aucune charge/)
    end
  end

  # Guarded where the payload it designates is concerned, and deliberately not
  # here: a part that declares no type still arrived, and the journal records
  # the gap rather than refusing the bytes over it.
  describe 'a message whose first part declares no type' do
    subject(:message) do
      document = Nokogiri::XML(real_envelope('request'))
      document.at_xpath("//eb:PartInfo/eb:PartProperties/eb:Property[@name='MimeType']",
        OotsNamespaces::NAMESPACES).remove

      described_class.new(document.to_xml)
    end

    it 'hands back the content under no type at all' do
      expect(message.first_part).to have_attributes(mime_type: nil, content: a_string_including('QueryRequest'))
    end
  end

  # No chapter fixes an encoding — 4.7.2 profiles `MimeType` and `CompressionType`,
  # and not the `CharacterSet` property the AS4 profile recommends — and chapter
  # 4.8 asks for the content whole. What arrived is archived, well formed or not.
  describe 'a first part that is not encoded in UTF-8' do
    subject(:message) { envelope_with_body('request') { "<query:QueryRequest>\xE9</query:QueryRequest>" } }

    it 'hands back the bytes as they came, without transcoding them' do
      content = message.first_part.content

      expect(content.bytes).to include(0xE9)
      expect(content.encoding).to eq(Encoding::UTF_8)
    end
  end

  # The reading goes past Nokogiri on purpose: bytes nobody can parse are the
  # ones an auditor most needs, and the gateway has already destroyed them.
  describe 'a message whose body is not XML at all' do
    subject(:message) { envelope_with_body('request') { 'pas du tout du XML' } }

    it 'still hands back the bytes' do
      expect(message.first_part.content).to eq('pas du tout du XML')
      expect { message.body }.to raise_error(UnreadableMessageError)
    end
  end

  # RG10 of OOTS-200. Chapter 4.7 §2.6.2 has a receiver of several versions
  # « support both the previous mechanism based on the SpecificationIdentifier
  # Slot […] and the SpecificationId ebMS message property ».
  describe 'the version a message is read in' do
    it 'takes the ebMS property when the header carries one' do
      message = described_class.new(real_envelope('request'))

      expect(message.specification).to eq(EdmSpecification::V2_0)
    end

    # What a correspondent of the 1.2 line sends: no property at all, the slot
    # of the body saying it.
    it 'falls back on the slot of the body when the header announces nothing' do
      expect(earlier_line_envelope.specification).to eq(EdmSpecification::V1_2)
    end

    # The property is read before the payload is opened, which is what lets a
    # body nobody can parse be refused in the version its sender meant.
    it 'prefers the property over a slot that contradicts it' do
      message = envelope_with_body('request') do |body|
        body.sub(EdmSpecification::V2_0.identifier, EdmSpecification::V1_2.identifier)
      end

      expect(message.specification).to eq(EdmSpecification::V2_0)
    end

    it 'reads a version France does not speak as the preferred one' do
      message = envelope_where('request', "//eb:Property[@name='SpecificationId']", 'oots-edm:v1.0')

      expect(message.specification).to eq(EdmSpecification.preferred)
    end

    # A message announcing nothing in its header and carrying a body nobody can
    # read: 1.2 is the line whose header carries no property, so that is the
    # likelier of the two, and the refusal goes back worded in it.
    it 'reads an unreadable body announcing nothing as a message of the 1.2 line' do
      unreadable = earlier_line_envelope { |_body| '<pas' }

      expect(unreadable.specification).to eq(EdmSpecification::V1_2)
    end
  end

  # `R-EDM-ebMS-019` asks the `ExchangeId` of the 2.0 line alone, and the ebMS3
  # envelope the `eb:ConversationId` of both.
  describe 'whether the header names an exchange' do
    let(:conversation) { '//eb:UserMessage/eb:CollaborationInfo/eb:ConversationId' }
    let(:exchange) { "//eb:UserMessage/eb:MessageProperties/eb:Property[@name='ExchangeId']" }

    it 'names one on the 2.0 line when it carries both identifiers' do
      expect(described_class.new(real_envelope('request'))).to be_identified
    end

    it 'names none on the 2.0 line without its exchange identifier' do
      expect(envelope_without('request', exchange)).not_to be_identified
    end

    it 'names none without a conversation, whatever the line' do
      expect(envelope_without('request', conversation)).not_to be_identified
      expect(earlier_line_envelope.tap { |m| allow(m).to receive(:conversation_id).and_return(nil) })
        .not_to be_identified
    end

    # France mints the exchange identifier of the 1.2 line for itself.
    it 'names one on the 1.2 line from the conversation alone' do
      expect(earlier_line_envelope).to be_identified
    end
  end

  # Chapter 4.7 §2.6.2: « In case of inconsistency between the message-level
  # SpecificationId property and the specification identifier expressed in the
  # payload, the message MUST be considered invalid and an appropriate error
  # MUST be returned. » Reported and nothing more — the chapter names no subject
  # for that error, so the journal is where the report lands.
  describe 'the two version announcements read against each other' do
    # The description is matched whole, and not by the two values it contains:
    # which of the two mechanisms drifted is the one thing this report exists to
    # say, and `include` would hold just as well with `header` and `body`
    # interpolated the wrong way round.
    it 'reports a body announcing another version than the header' do
      expect(inconsistent.inconsistencies).to contain_exactly(have_attributes(
        rule: include('TDD 4.7 §2.6.2'),
        description: "La propriété SpecificationId de l'entête annonce oots-edm:v2.0, et le slot SpecificationIdentifier du corps oots-edm:v1.2.",
      ))
    end

    # Named as it arrived, and never through `EdmSpecification.resolve`: its
    # fallback on the preferred version applies to the line a message is *read*
    # in, and applying it here would print `oots-edm:v2.0` on both sides of a
    # disagreement.
    it 'names a version France does not speak as it arrived' do
      announcing_v1_0 = envelope_with_body('responseWithAttachment') do |body|
        body.sub(EdmSpecification::V2_0.identifier, 'oots-edm:v1.0')
      end

      expect(announcing_v1_0.inconsistencies.sole.description)
        .to include(EdmSpecification::V2_0.identifier, 'oots-edm:v1.0')
    end

    it 'reports nothing of a response whose header and body agree' do
      message = described_class.new(real_envelope('responseWithAttachment'))

      expect(message.inconsistencies).to be_empty
    end

    # `EdmSpecification#announced_in_header?`: the 1.2 line carries no such
    # property at all, so its body has nothing to disagree with.
    it 'reports nothing of a response of the 1.2 line, whose header announces nothing' do
      expect(earlier_line_response.inconsistencies).to be_empty
    end

    # `R-EDM-RESP-S009` is what counts an absent slot. A value that is not there
    # expresses no identifier, where the chapter speaks of the one « expressed
    # in the payload ».
    it 'reports nothing of a body carrying no SpecificationIdentifier slot' do
      expect(envelope_without_specification_slot('responseWithAttachment').inconsistencies).to be_empty
    end

    # Nor does it raise where the body does: the reading that would have found
    # the slot is the very one that fails, and the envelope is journalled all
    # the same.
    it 'reports nothing of a body that is not well-formed XML, and does not raise' do
      unreadable = envelope_with_body('responseWithAttachment') { |_body| '<pas' }

      expect(unreadable.inconsistencies).to be_empty
    end

    # A report and not a switch: every other reader still works in the version
    # the header settled, which is what makes the packaging violations behind
    # the inconsistency appear at all.
    it 'leaves the version the message is read in where it was' do
      expect(inconsistent.specification).to eq(EdmSpecification::V2_0)
    end

    def inconsistent = envelope_announcing_two_specifications('responseWithAttachment')
  end
end
