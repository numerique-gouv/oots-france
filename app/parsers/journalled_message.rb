# What a retrieved message says of itself, as the columns of chapter 4.8.
#
# Every field is read under `readable`, one by one and never around the whole
# hash: a literal evaluates every value before it builds anything, so one
# unreadable field would discard the ones already read.
class JournalledMessage
  ACTIONS = {
    EbmsAction::EXECUTE_QUERY_REQUEST => :received_request,
    EbmsAction::EXECUTE_QUERY_RESPONSE => :received_response,
    EbmsAction::EXCEPTION_RESPONSE => :received_error,
  }.freeze

  # `exchange` is nil where there is none: an arriving response is judged
  # against the version its own request was written in, which is the exchange's
  # and nothing else's.
  def initialize(message:, message_id:, exchange: nil)
    @message = message
    @message_id = message_id
    @exchange = exchange
  end

  def attributes = arrived.merge(readable(:body) { body } || {})

  # The exchange's identifier before the header's: on the 1.2 line the header
  # names none, and the one France minted is what joins the line to its exchange.
  #
  # The part gets its own reading, and not one of the body's fields: a body
  # Nokogiri refuses is exactly the one whose bytes an auditor needs, and the
  # chapter asks for them whether or not anything could be made of them.
  def arrived
    {
      ebms_action: message.action,
      conversation_id: message.conversation_id,
      exchange_id: exchange&.exchange_id || message.exchange_id,
      message_id:,
      **AuditEvent.circulated(readable(:regrep_body) { message.first_part }),
      ebms_header: message.ebms_header,
    }
  end

  private

  attr_reader :message, :message_id, :exchange

  def body = ACTIONS.key?(message.action) ? send(ACTIONS.fetch(message.action)) : {}

  def received_request
    request = message.body

    {
      request_id: readable(:request_id) { request.request_id },
      procedure_code: readable(:procedure_code) { request.procedure_code },
      evidence_type_id: readable(:evidence_type_id) { request.evidence_type.id },
      **requesting_party(request),
      **AuditEvent.providing_authority(french_provider),
      **(readable(:evidence_subject) { AuditEvent.subject(request.beneficiary) } || {}),
    }
  end

  # `R-EDM-REQ-C073` requires an address on the agent classified `ER`, and only
  # the country within it: the only place a received request names the country
  # asking.
  def requesting_party(request)
    requester = readable(:requesting_authority) { request.requester }
    return {} if requester.nil?

    { country_code: requester.address.country, **AuditEvent.requesting_authority(requester) }
  end

  # Chapter 4.8 asks the response flow for both parties, the response identifier
  # and the evidence identifier, and its §3.2 for « the information included in
  # the evidence response, with the exception of the evidence itself ». Chapter
  # 4.5.2 makes `sdg:IsAbout` the subject the provider confirms having matched,
  # which may differ from the one asked for.
  def received_response
    {
      **response_correlation,
      **answering_parties,
      detail: readable(:business_rules) { broken_rules },
      **AuditEvent.fingerprint(readable(:evidence) { carried_evidence }),
      **(readable(:evidence_subject) { AuditEvent.subject(message.body.evidence_subject) } || {}),
    }
  end

  # Each reading guarded on its own: `message.body` itself raises on an envelope
  # Nokogiri refuses, so an unguarded one would cost the line every field already
  # read.
  def answering_parties
    provider = readable(:providing_authority) { message.body.provider }

    {
      country_code: provider&.address&.country,
      **AuditEvent.authorities(requesting: readable(:requesting_authority) { message.body.requester },
        providing: provider),
    }
  end

  # The three identifiers chapter 4.8 asks the response flow for.
  def response_correlation
    {
      request_id: readable(:request_id) { message.body.request_id },
      response_id: readable(:response_id) { message.body.response_id },
      evidence_identifier: readable(:evidence_identifier) { message.body.evidence_identifier },
    }
  end

  # Chapter 4.8 lists « Preview Location » among what an evidence requester logs
  # of an error response. Recorded as declared and not as `preview_location` vets
  # it: the address France refused to follow is the one an auditor will ask about.
  #
  # `detail` holds both what the correspondent said and what the report breaks
  # saying it, the chapter's table leaving one column for either.
  def received_error
    error = message.body

    {
      request_id: readable(:request_id) { error.request_id },
      edm_error_code: readable(:edm_error_code) { error.code },
      country_code: readable(:country_code) { error.provider_country },
      detail: refusal_detail(error),
      preview_location: readable(:preview_location) { error.declared_preview_location },
    }
  end

  # Read apart: an exception too malformed to say its own message must not cost
  # the line the rules that say so.
  def refusal_detail(error)
    said = [readable(:detail) { error.message }, readable(:business_rules) { broken_rules }]

    said.compact_blank.join(' ').presence
  end

  # Nothing is refused over these rules, so this column is the only place the
  # departure is ever read.
  #
  # The envelope's own contradictions come first: chapter 4.7 §2.6.2 says the
  # message is invalid whole, and a body read in the line its header announced
  # breaks the rules of the line its own slot claimed.
  def broken_rules
    rules = message.inconsistencies + message.body.violations(expected: exchange&.specification)

    rules.map(&:sentence).join(' ').presence
  end

  # Chapter 4.5.2 lets a conformant response carry no evidence part at all — a
  # deferral, or a package empty because nothing matched or the user kept nothing
  # at preview. Looking for a part the envelope never declared would report the
  # ordinary case as unreadable.
  #
  # Asked of the header rather than of the status or of the body: a deferral may
  # carry the pieces that *are* available, and a body too malformed to parse is
  # exactly the one whose evidence fingerprint an auditor still needs.
  #
  # Chapter 4.8 §3.2 asks for evidence content referenced, whatever its format,
  # and the line has one set of columns.
  def carried_evidence
    format = exchange&.requested_format
    return message.evidence(format) if format && message.carries_evidence?(format)

    message.first_evidence
  end

  # A message we cannot read must still be journalled. Said aloud all the same:
  # `SettleExchange` takes the evidence from the envelope and the requester from
  # the exchange, never from the body, so the two parties chapter 4.8 asks for
  # can go missing from the row while the exchange succeeds.
  def readable(field)
    yield
  rescue UnreadableMessageError => e
    Rails.logger.warn(LogLine.t('lib.audit_trail.unreadable_field', field:, error: e.message))
    nil
  end

  def french_provider = EvidenceProvider.french
end
