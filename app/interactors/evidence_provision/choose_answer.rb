module EvidenceProvision
  # The order below is the whole of this step, and it is significant: chapter
  # 4.4 has a data service implementing timeout « return a timeout exception
  # response … instead of a successful response », which puts the deadline last,
  # where the successful answer is chosen — a procedure nobody serves is worth
  # `EDM:ERR:0004` however late the request.
  #
  # A second request of chapter 4.9 escapes T1: T3 of `PreviewSession` bounds
  # it, counted from its own arrival (chapter 4.10 §6.1). And the preview is
  # asked where an answer would otherwise go, never before a refusal or a
  # deferral. Where no document matches the user, step 4 of §2 allows the
  # empty list at once, « independent of the value of the
  # "PossibilityForPreview" flag »: for a test type that matches nobody,
  # France still asks for the preview a request allows, so that the user
  # reads why on the space (§1); a student status the registry does not know
  # is the empty list at once.
  class ChooseAnswer < ApplicationInteractor
    include PreviewAnswers
    include StudentStatusAnswers

    # Chapter 4.4 states this duty in prose and numbers no rule for it, so the
    # detail names the chapter where every other one names a rule.
    REPLAYED_IDENTIFIER = 'TDD 4.4: request identifier already used'.freeze

    def call
      # Outside the rescue, because a request whose requester cannot be read
      # cannot be answered at all: the response would have no final recipient.
      context.requester = request.requester

      context.answer = chosen_or_invalid
    end

    private

    def request_id = context.request_id

    def request = context.message.body

    # Built at each answer rather than once: `request_id` is only set by
    # `chosen_or_invalid`, and stays nil where reading it is what refused.
    def answers = AnswerBuilder.new(message: context.message, request_id:, uuid:)

    # The exception's detail is bound and not dropped: it is the whole of what a
    # correspondent will learn about their own mistake.
    #
    # The identifier is read here and not beside the requester, so that
    # `R-EDM-REQ-S004` refusing it leaves `request_id` nil: the answer then
    # carries no `requestId` at all rather than one that would break
    # `R-EDM-ERR-S004`. This is also the only place that can produce that nil,
    # and it produces `INVALID_REQUEST` with it — which is what `R-EDM-ERR-C025`
    # demands of a response omitting the attribute, and of no other.
    def chosen_or_invalid
      context.request_id = request.request_id
      chosen_answer
    rescue UnreadableMessageError => e
      refusal(EdmException::INVALID_REQUEST.with_detail(e.detail))
    end

    def chosen_answer
      refuse_what_cannot_be_answered_at_all

      return refusal(EdmException::OBJECT_NOT_FOUND) unless answered?
      return refusal(EdmException::UNSUPPORTED_CAPABILITY) unless served_distribution(request.evidence_type)
      return second_exchange if request.preview_location

      timely_answer
    end

    def timely_answer
      return refusal(EdmException::TIMEOUT) if expired?
      return deferral if ProcedureCode.deferred?(procedure_code)
      return student_status_answer if student_status?
      return preview_required if request.possibility_for_preview?
      return empty_list if ServedEvidenceType.unmatched?(request.evidence_type)

      served
    end

    def procedure_code = request.procedure_code

    def answered? = served_type? || ProcedureCode.deferred?(procedure_code)

    # The student status is a natural person's: France holds none of a legal
    # person, and « Object not found » says so (chapter 4.5.3, `EDM:ERR:0004`).
    def served_type?
      ServedEvidenceType.served?(request.evidence_type) &&
        (!student_status? || request.beneficiary.is_a?(NaturalPerson))
    end

    def student_status? = ServedEvidenceType.student_status?(request.evidence_type)

    def refuse_what_cannot_be_answered_at_all
      reject_unless_expected_version
      request.validate!
      reject_if_already_answered
    end

    def expired? = ResponseDeadline.passed?(context.message.sent_at)

    # `R-EDM-ebMS-019` requires the `SpecificationId` property and `-038` fixes
    # its value — both of 2.0.1 alone. A message read on the 1.2 line is
    # therefore not asked for the property at all: 1.2 announces itself in its
    # body slot and nowhere else, and demanding one here would refuse every
    # conformant 1.2 correspondent.
    #
    # Where the property is asked for, the version the message is read in is the
    # one it announced: `require_expected_specification` then pins the body to
    # that same version, so checking the header against it settles the pair —
    # the inconsistency chapter 4.7 §2.6.2 has the receiver reject.
    def reject_unless_expected_version
      expected = context.message.specification
      return unless expected.announced_in_header?

      announced = context.message.specification_id
      return if announced == expected.identifier

      refuse(announced.blank? ? 'R-EDM-ebMS-019' : 'R-EDM-ebMS-038',
        I18n.t('interactors.evidence_provision.choose_answer.unexpected_version',
          announced: announced.presence || I18n.t('interactors.evidence_provision.choose_answer.unnamed_version'),
          expected: expected.identifier))
    end

    # Chapter 4.4: « A Data Service MUST reject requests that use identifiers
    # that were used in previously processed requests. » Asked of the journal,
    # which remembers every request identifier received: the exchange cannot
    # tell a repeat from a first arrival, `IncomingMessage::Process` having
    # correlated the repeat to the row of the first before this step runs. The
    # arriving message has a line there already — `IncomingMessage::Process`
    # journals before it dispatches — hence `except:`.
    def reject_if_already_answered
      return unless AuditEvent.request_already_received?(request_id, except: context.message_id)

      refuse(REPLAYED_IDENTIFIER,
        I18n.t('interactors.evidence_provision.choose_answer.request_replayed', id: request_id))
    end

    def refuse(detail, message) = raise(UnreadableMessageError.new(message, detail:))

    # The order here is the whole of what makes the document say the truth, and
    # it is the reverse of what a reading order would suggest: the reference is
    # minted first, so that the body — which needs nothing else of the
    # attachment — can be built before the document exists; the body settles the
    # evidence identifier and the instant; and the document is produced from
    # those two, so that it carries the identifier the response gives it and the
    # date the `IssueDateTime` slot gives it. Drawing the reference first also
    # keeps the sequence of identifiers the reference messages were built with.
    def served
      reference = OutgoingEnvelopeBuilder.payload_reference(uuid.next)
      body = response_body(reference)
      served_with(body, evidence(body))
    end

    def served_with(body, document)
      attachment = answers.attachment(body, document)

      Answers::Served.new(envelope: wrap(body, EbmsAction::EXECUTE_QUERY_RESPONSE, attachment:),
        identifier: body.document_id, evidence: served_evidence(body, attachment, document))
    end

    def served_distribution(evidence_type) = ServedEvidenceType.distribution_for(evidence_type)

    def response_body(reference)
      evidence_body(beneficiary: request.beneficiary, evidence_type: request.evidence_type, reference:)
    end

    def evidence_body(beneficiary:, evidence_type:, reference:, **)
      answers.evidence_response(beneficiary:, evidence_type:, evidence_reference: reference, **)
    end

    # After the timeout: a correspondent that has already given up has no use
    # for an appointment.
    def deferral
      body = answers.deferred_response

      Answers::Deferral.new(envelope: wrap(body, EbmsAction::EXECUTE_QUERY_RESPONSE),
        identifier: body.document_id, available_at: body.available_at)
    end

    # The document as the answer carries it: the `cid:` the header declares and
    # the body references through its `rim:RepositoryItemRef`, so the journal
    # records the reference chapter 4.8 asks the data service for rather than a
    # second one minted beside it.
    def served_evidence(body, attachment, document)
      Evidence.new(
        identifier: body.evidence_id,
        part: MimePart.new(mime_type: attachment.mime_type, content_id: attachment.identifier, content: document),
      )
    end

    def refusal(exception)
      body = answers.error_response(exception)

      Answers::Refusal.new(envelope: wrap(body, EbmsAction::EXCEPTION_RESPONSE),
        identifier: body.document_id, exception:)
    end

    # The builder and not its render: `JournalAnswer` reads the first MIME part
    # back from it, and rendering twice would mint a second message identifier.
    def wrap(body, action, attachment: EmptyAttachment.new) = answers.envelope(body, action, attachment:)

    # Everything read off `body` and nothing off `request`: what the document
    # says of an evidence must be what the response says of it, and reading half
    # of it elsewhere would let the two drift.
    def evidence(body)
      EvidenceDocumentBuilder.new(
        evidence_id: body.evidence_id, instant: body.instant,
        evidence_type: body.evidence_type, beneficiary: body.beneficiary,
      ).render
    end
  end
end
