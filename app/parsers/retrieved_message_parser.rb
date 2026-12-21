# A `retrieveMessageResponse` envelope: the ebMS header, the RegRep body it
# carries base64-encoded, and the evidence alongside when there is one.
class RetrievedMessageParser
  include OotsNamespaces

  REGREP = 'application/x-ebrs+xml'.freeze

  # Chapter 4.7 §2.6.2 has the property « always correspond to the specification
  # identifier of the main ebMS payload message », and a message where the two
  # disagree « considered invalid ». Named under the chapter and not under a
  # rule, as `AgentConformance::AGENT_NAME_REQUIRED` is: no published assertion
  # crosses the header and the body — the Schematron of the bodies binds no
  # `eb:` prefix, and `EDM-ebMS.sch` neither `rim` nor `query`.
  CONSISTENT_SPECIFICATION = 'TDD 4.7 §2.6.2: SpecificationId property and SpecificationIdentifier slot agree'.freeze

  # The envelope as the gateway handed it over. `retention_downloaded="0"`
  # erases the message on retrieval, so this is what a preview keeps to answer
  # the second request once the user has decided (chapter 4.9 §3).
  attr_reader :raw

  def initialize(xml)
    @raw = xml
    @document = Nokogiri::XML(xml)
    raise UnreadableMessageError, I18n.t('parsers.retrieved_message.unreadable_envelope') if @document.errors.any?

    @header = EbmsHeaderParser.new(@document)
  end

  delegate :action, :service, :conversation_id, :exchange_id, :final_recipient, :original_sender, :sender, :sender_party_id, :sent_at,
    :specification_id, to: :header

  # The EDM version this message is read in, which chapter 4.7 §2.6.2 has a
  # receiver of several settle from « both the previous mechanism based on the
  # SpecificationIdentifier Slot […] and the SpecificationId ebMS message
  # property ». The property first, and not merely as a shortcut: it is readable
  # where the payload is not, which is what lets a severely malformed body be
  # refused in the version its sender meant.
  #
  # A version France does not speak falls back on the preferred one — see
  # `EdmSpecification.resolve` — and a body that cannot be read at all, with no
  # property to go on, is taken for a 1.2 message: 1.2 is the line that carries
  # no property, so a message carrying none and saying nothing else is far more
  # likely to be one of its.
  def specification
    @specification ||= EdmSpecification.resolve(announced_specification)
  end

  # Whether the header names an exchange to open a row under. `R-EDM-ebMS-019`
  # requires the `ExchangeId` property — `-018` only counts them — and the
  # ebMS3 envelope requires the `eb:ConversationId` element, `R-EDM-ebMS-017`
  # fixing its shape alone.
  #
  # The property is asked of the 2.0 line and of it alone: `R-EDM-ebMS-037` and
  # `-038` are rules 2.0.1 carries and 1.2.5 does not, so a conformant 1.2
  # request has no `ExchangeId` to give, and France mints one for it. The
  # conversation is required either way, the ebMS3 envelope carrying it in both.
  def identified?
    return false if conversation_id.blank?

    exchange_id.present? || !specification.exchange_named_in_header?
  end

  # What the message contradicts in itself: the two version announcements read
  # against each other, here because this is the one place both are readable —
  # `specification` has already picked the header's, and the readers of the body
  # see no envelope. A collection, like the `violations` of a body, so that
  # `AuditTrail` composes the two by joining them.
  #
  # Read and recorded, never refused: the chapter names no subject for the
  # « appropriate error » it asks for, and chapter 4.5.3 opens no error path
  # from a requester back to a provider — the reasoning `BusinessRuleViolation`
  # holds for everything a received message breaks.
  #
  # Nothing to compare is not a disagreement. A 1.2 header carries no property
  # at all — `EdmSpecification#announced_in_header?` — an absent slot is what
  # `R-EDM-RESP-S009` and `R-EDM-ERR-S009` count, and a body nobody can parse
  # expresses no identifier, where the chapter speaks of the one « expressed in
  # the payload ».
  #
  # Both values are named as they arrived, and never through
  # `EdmSpecification.resolve`: its fallback on the preferred version would
  # erase precisely what an auditor opens this column for.
  def inconsistencies
    return [] if specification_id.blank?

    announced_in_body = body_specification
    return [] if announced_in_body.blank? || announced_in_body == specification_id

    [BusinessRuleViolation.new(rule: CONSISTENT_SPECIFICATION,
      description: I18n.t('parsers.retrieved_message.inconsistent_specification',
        header: specification_id, body: announced_in_body))]
  rescue UnreadableMessageError
    []
  end

  # The ebMS action decides, and it alone: a response status says nothing about
  # the body's shape, and the exception type carries a prefix that identifies no
  # namespace, per OotsNamespaces.
  def body
    @body ||= case action
              when EbmsAction::EXECUTE_QUERY_REQUEST then EvidenceRequestParser.new(body_document, specification:)
              when EbmsAction::EXECUTE_QUERY_RESPONSE then EvidenceResponseParser.new(body_document, specification:)
              when EbmsAction::EXCEPTION_RESPONSE then ErrorResponseParser.new(body_document, specification:)
              else raise UnreadableMessageError, I18n.t('parsers.retrieved_message.unknown_action', action:)
              end
  end

  def lcm_body = LcmResponseParser.new(body_document)

  # What is kept of such a response: its RegRep body as received, or the
  # envelope whole where no body can be found.
  def lcm_content
    as_text(payload(REGREP))
  rescue UnreadableMessageError
    raw
  end

  # The evidence of `mime_type` as it arrived, and the part that carried it:
  # chapter 4.8 asks the response flow for « MIME type and MIME content
  # identifier » of evidence content referenced by a `rim:RepositoryItemRef`,
  # and the reference it names is the `href` of the `eb:PartInfo` — the same
  # `cid:` on both sides.
  #
  # Looked up by type, as the payload itself is: chapter 4.7 §5 gives each
  # `RegistryObject` its own MIME part, so a response may carry several, and
  # the one asked for is the format the exchange requested. The identifier is
  # recorded from the header rather than read back from the body, which
  # nothing here parses for it.
  def evidence(mime_type)
    declared = payload_part(mime_type)

    part_from(declared, payload_at(declared[:href]))
  end

  # The first evidence part the envelope declares, whatever its type, the
  # RegRep body apart, or nil where it declares none: what the journal records
  # of a response whose part of the requested format is missing, or that
  # answers no exchange at all.
  def first_evidence
    declared = evidence_parts.first

    part_from(declared, payload_at(declared[:href])) if declared
  end

  # Whether the envelope declares a part for the evidence of `mime_type`.
  # Chapter 4.5.2 lets a response carry none and stay conformant —
  # one announcing the evidence for later, and equally one whose package is
  # empty « if no matching Evidence is available or if the user decides not to
  # use any of them during preview ». Read from the header, which is also where
  # the evidence itself is looked up: the status says nothing here, a deferral
  # being allowed to carry the pieces that are available while flagging that
  # others are not.
  def carries_evidence?(mime_type) = declared_part(mime_type).present?

  # A response saying that no evidence matches, read on the body and on the
  # envelope together: chapter 4.7 §5 has the message carry « as many additional
  # MIME parts as there are RegistryObject elements », so an empty list adds
  # none. A list that names an object the envelope does not carry is not this —
  # it is a response missing its evidence, and unreadable as such.
  def reports_no_evidence?
    body.matches_nothing? && header.payload_parts.all? { |part| part[:mime_type] == REGREP }
  end

  # The `eb:Messaging` element as the gateway handed it over, which the journal
  # keeps beside the first part: `retention_downloaded="0"` leaves no other copy.
  # Copied into a document of its own, since a node serialised in place drops
  # the namespace declarations it inherits from the envelope.
  def ebms_header
    messaging = Nokogiri::XML::Document.new
    messaging.root = at(document, '//eb:Messaging').dup
    messaging.root.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
  end

  # The first MIME part as it arrived, bytes and declared type: chapter 4.8 asks
  # both its tables for it, and `retention_downloaded="0"` has Domibus erase the
  # message the instant `retrieveMessage` returns — nothing can read it twice.
  #
  # Read past Nokogiri deliberately, and by position rather than by type: a body
  # too malformed to parse is the one an auditor most needs the bytes of, and
  # `body_document` would raise before it.
  def first_part
    declared = header.payload_parts.first
    raise UnreadableMessageError, I18n.t('parsers.retrieved_message.no_part') if declared.nil?
    # Guarded like the identifier `payload` looks up, and for a sharper reason:
    # a missing attribute reads as nil on both sides, so an unguarded lookup
    # would match the first payload declaring no identifier and hand back its
    # bytes as the announced part.
    raise UnreadableMessageError, I18n.t('parsers.retrieved_message.part_without_href') if declared[:href].nil?

    part_from(declared, as_text(payload_at(declared[:href])))
  end

  private

  attr_reader :document, :header

  def announced_specification
    return specification_id if specification_id.present?

    body_specification
  rescue UnreadableMessageError
    EdmSpecification::V1_2.identifier
  end

  def body_specification
    text_at(body_document, "//rim:Slot[@name='SpecificationIdentifier']/rim:SlotValue/rim:Value")
  end

  def body_document
    @body_document ||= begin
      parsed = Nokogiri::XML(payload(REGREP))
      raise UnreadableMessageError, I18n.t('parsers.retrieved_message.unreadable_body') if parsed.errors.any?

      parsed
    end
  end

  def part_from(declared, content)
    MimePart.new(mime_type: declared[:mime_type], content_id: declared[:href], content:)
  end

  def payload(mime_type) = payload_at(payload_part(mime_type)[:href])

  def payload_part(mime_type)
    declared = declared_part(mime_type)
    raise UnreadableMessageError, I18n.t('parsers.retrieved_message.no_payload', type: mime_type) if declared.nil?

    declared
  end

  def declared_part(mime_type) = header.payload_parts.find { |part| part[:mime_type] == mime_type && part[:href] }

  def evidence_parts = header.payload_parts.select { |part| part[:href] && part[:mime_type] != REGREP }

  # Base64 decodes to bytes; the journal keeps this part as text, so they are
  # tagged and never transcoded. Bytes that are not valid UTF-8 are kept as they
  # came: no chapter fixes an encoding — 4.7.2 profiles `MimeType` and
  # `CompressionType`, and not the `CharacterSet` property the AS4 profile
  # recommends — and chapter 4.8 asks for the content whole. What is archived is
  # therefore what arrived, well formed or not: this is a log, not a validator.
  def as_text(bytes) = bytes.force_encoding(Encoding::UTF_8)

  def payload_at(identifier)
    encoded = all(document, '//soap:Body/ws:retrieveMessageResponse/payload')
      .find { |payload| attribute(payload, 'payloadId') == identifier }
      &.then { |payload| text_at(payload, './value') }

    raise UnreadableMessageError, I18n.t('parsers.retrieved_message.payload_missing', id: identifier) if encoded.nil?

    Base64.decode64(encoded)
  end
end
