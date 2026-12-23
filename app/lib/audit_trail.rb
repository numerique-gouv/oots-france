# Writes the exchange log of chapter 4.8.
#
# A failure to write is never caught: a trace the regulation requires,
# silently missing, is worse than a request that fails loudly.
class AuditTrail
  RECEIVED_EVENTS = {
    EbmsAction::EXECUTE_QUERY_REQUEST => 'request_received',
    EbmsAction::EXECUTE_QUERY_RESPONSE => 'response_received',
    EbmsAction::EXCEPTION_RESPONSE => 'error_received',
  }.freeze

  # Chapter 4.8 §3.1 asks the requester for « Content of the PreviewLocation
  # slot and URL visited by user »: the second request names the link the user
  # was presented, which is all the requester knows of the visit — the slot
  # itself reads in `regrep_body`, as emitted.
  def request_sent(exchange:, requester:, provider:, beneficiary:, evidence_type:, request_id:, message_id:,
                   first_part:, ebms_header:, preview_location: nil)
    record(
      'request_sent',
      ebms_action: EbmsAction::EXECUTE_QUERY_REQUEST,
      **borne_by(exchange),
      evidence_type_id: evidence_type&.id,
      request_id:,
      message_id:,
      preview_location:,
      **AuditEvent.authorities(requesting: requester, providing: provider),
      **AuditEvent.subject(beneficiary),
      **AuditEvent.circulated(first_part),
      ebms_header:,
    )
  end

  # Article 17 does not reach these refusals, and neither does Domibus, which
  # sees no message at all: without this line, an authenticated caller turned
  # away leaves no trace anywhere.
  def request_refused(requester_id:, procedure_code:, country_code:, reason:, exchange: nil)
    record(
      'request_refused',
      conversation_id: exchange&.conversation_id,
      exchange_id: exchange&.exchange_id,
      evidence_requester_id: requester_id,
      procedure_code:,
      country_code:,
      detail: reason,
    )
  end

  # The bytes are the WS plugin's answer and not the correspondent's message, so
  # they do not belong in `regrep_body`, which holds the RegRep document as it
  # circulated. `message_id` is the way into the *Message Log* of the console,
  # where the protocol layer kept what this one could not.
  def message_unreadable(message_id:, reason:)
    record('message_unreadable', message_id:, detail: reason)
  end

  def message_unhandled(message:, message_id:)
    record(
      'message_unhandled',
      **JournalledMessage.new(message:, message_id:).arrived,
      detail: I18n.t('lib.audit_trail.unhandled_action', action: message.action),
    )
  end

  def answer_not_sent(reason:, exception: nil, **answer)
    record('answer_not_sent', **undelivered(reason:, exception:, **answer))
  end

  # A line saying the gateway did not take the answer would affirm what the code
  # knows it does not know.
  def answer_outcome_unknown(reason:, exception: nil, **answer)
    record('answer_outcome_unknown', **undelivered(reason:, exception:, **answer))
  end

  # Recorded before the message is dispatched, and not inside the handler that
  # deals with it: a request too malformed to answer, or a response naming an
  # exchange we never opened, must be logged all the same.
  def message_received(message:, message_id:, exchange: nil)
    record(RECEIVED_EVENTS.fetch(message.action),
      **JournalledMessage.new(message:, message_id:, exchange:).attributes)
  end

  # Chapter 4.8's response table asks for the evidence identifier from the
  # requester and from the data service alike.
  def response_sent(evidence:, **answer)
    record('response_sent', ebms_action: EbmsAction::EXECUTE_QUERY_RESPONSE,
      evidence_identifier: evidence&.identifier, **answered(**answer),
      **AuditEvent.fingerprint(evidence&.part))
  end

  # Chapter 4.8 §3.2 asks the data service for the `PreviewLocation` it issued.
  def error_sent(exception:, preview_location: nil, **answer)
    record('error_sent', ebms_action: EbmsAction::EXCEPTION_RESPONSE,
      edm_error_code: exception.code, detail: exception.detail, preview_location:, **answered(**answer))
  end

  # Chapter 4.8 §3.2 asks the preview space for the « URL visited », and
  # article 17(2) of implementing regulation 2022/1463 for the user's decision
  # — or that they left without one, `decision` then nil.
  def preview_visited(session:, location:)
    record('preview_visited', **previewed(session), preview_location: location)
  end

  # The return address of chapter 4.9 §5 is this deployment's own addition to
  # the log: the address visited, and nothing of who visited it.
  def return_to_procedure(exchange:, location:)
    record('return_to_procedure', **borne_by(exchange), preview_location: location)
  end

  # The identity check of chapter 4.9 §2, step 18: its outcome alone, never
  # the attributes it compared — article 17(1) asks for what happened, and the
  # subject the request carried is logged already.
  def preview_identified(session:, outcome:)
    record('preview_identified', **previewed(session), detail: outcome)
  end

  def preview_decided(session:, decision:)
    record('preview_decided', **previewed(session), detail: decision || AuditEvent::UNDECIDED)
  end

  # The two grounds chapter 4.4 names, and the reservation this deployment adds
  # so that one of them holds.
  def response_refused(exchange:, reason:)
    record(
      'response_refused',
      **borne_by(exchange),
      request_id: exchange.request_id,
      detail: reason,
    )
  end

  def evidence_delivered(exchange:, evidence:)
    record(
      'evidence_delivered',
      **borne_by(exchange),
      **AuditEvent.fingerprint(evidence),
    )
  end

  # The evidence France held, erased without the requester having withdrawn it.
  def evidence_erased(exchange:, evidence:, reason: nil)
    record(
      'evidence_erased',
      **borne_by(exchange),
      **AuditEvent.fingerprint(evidence),
      detail: reason,
    )
  end

  private

  # Both identifiers of chapter 4.4, and never one alone: the exchange's is what
  # joins these rows to the exchange they belong to, and the conversation's is
  # what gathers the exchanges of one user's session — what chapter 4.7 gives
  # the `ConversationId` for: tracking a user's interactions, and troubleshooting.
  def borne_by(exchange)
    {
      conversation_id: exchange.conversation_id,
      exchange_id: exchange.exchange_id,
      procedure_code: exchange.procedure_code,
      country_code: exchange.country_code,
      evidence_requester_id: exchange.evidence_requester_id,
    }
  end

  # The exchange's identifier comes before the header's for the reason
  # `JournalledMessage#arrived` gives.
  def answered(exchange:, message:, requester:, provider:, request_id:, response_id:, message_id:, first_part:,
               ebms_header:)
    {
      conversation_id: message.conversation_id,
      exchange_id: exchange&.exchange_id || message.exchange_id,
      message_id:,
      request_id:,
      response_id:,
      # Where France answers, the country the answer goes to is the one the
      # request named — `R-EDM-REQ-C073` requiring it on the agent classified
      # `ER`. Our own response carries no address for that agent: the TDD ask
      # for one on the party answering, not on the party answered.
      country_code: requester&.address&.country,
      **AuditEvent.authorities(requesting: requester, providing: provider),
      **AuditEvent.circulated(first_part),
      ebms_header:,
    }
  end

  def undelivered(reason:, exception:, **answer)
    {
      ebms_action: exception ? EbmsAction::EXCEPTION_RESPONSE : EbmsAction::EXECUTE_QUERY_RESPONSE,
      edm_error_code: exception&.code,
      detail: reason,
      **answered(**answer),
    }
  end

  def previewed(session) = { conversation_id: session.conversation_id, exchange_id: session.exchange_id }

  def record(event_type, **attributes)
    AuditEvent.create!(event_type:, occurred_at: Time.current, **attributes)
  end
end
