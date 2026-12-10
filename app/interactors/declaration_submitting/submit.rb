module DeclarationSubmitting
  # Submits to the Lifecycle Management interface the combined submission of
  # what the directories publish for France, read past the cache at each
  # submission (chapter 3.6.3 §3.1: a submission replaces everything a member
  # state publishes) — or the declaration a step before revised from that
  # reading.
  #
  # A submission the console opened beforehand, still preparing, receives the
  # message; the command opens its own.
  class Submit < ApplicationInteractor
    def call
      declaration = context.declaration || reading.read
      refuse_incomplete(declaration)

      context.declaration = declaration
      deliver(SubmitObjectsRequestBuilder.new(declaration:, uuid:))
    rescue CommonServicesError => e
      fail_with_error(:common_services_refused, errors: [e.message])
    rescue ConfigurationError => e
      fail_with_error(:invalid_configuration, errors: [e.message])
    end

    private

    def reading = context.reading ||= Directories::FrenchDeclaration.new

    def submission = context.submission

    def refuse_incomplete(declaration)
      gaps = declaration.missing
      return if gaps.empty?

      fail_with_error(:declaration_incomplete, errors: gaps.map(&:to_s))
    end

    def deliver(request)
      payload_id = OutgoingEnvelopeBuilder.payload_reference(request.request_uuid)
      header = LcmHeaderBuilder.new(payload_id:, conversation_id: request.request_id, clock:, uuid:).render
      message = request.render

      envelope = SubmitMessageBuilder.new(body: message, header:, payload_id:).render

      context.submission = open_submission(request.request_id, header, message)
      hand_over(envelope)
    end

    def open_submission(request_id, header, message)
      return prepared(request_id, header, message) if submission&.preparing?

      opened = LcmSubmission.open(timeout: LcmSubmission::RESPONSE_TIMEOUT, now: clock.now, request_id:, header:, message:)
      fail_with_error(:lcm_submission_waiting) if opened.nil?

      opened
    end

    def prepared(request_id, header, message)
      fail_with_error(:lcm_submission_expired) unless submission.prepared!(request_id:, header:, message:, sent_at: clock.now)

      submission
    end

    def hand_over(envelope)
      submission.sent!(gateway.submit(envelope).message_id)
    rescue ConfigurationError => e
      settle_unsent(e, :not_sent!)
      raise
    rescue Faraday::Error, UnreadableMessageError => e
      settle_unsent(e, nothing_left?(e) ? :not_sent! : :unconfirmed!)
    end

    # A fault, a refusal of the request itself (4xx), a connection refused at its
    # opening or a host that does not resolve prove that nothing left. A timeout, a connection lost once the
    # request was written or an answer without an identifier may follow a
    # message the gateway accepted: the submission then stays pending, under
    # its deadline, and its answer still settles it.
    def nothing_left?(error)
      error.is_a?(SubmissionRefused) || error.is_a?(Faraday::ClientError) ||
        error.cause.is_a?(Errno::ECONNREFUSED) || error.cause.is_a?(SocketError)
    end

    def settle_unsent(error, outcome)
      Rails.logger.warn(LogLine.t('interactors.declaration_submitting.submit.unsent',
        request_id: submission.request_id, error: "#{error.class}: #{error.message}"))
      submission.public_send(outcome, error.message)
    end
  end
end
