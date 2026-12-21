module DeclarationSubmitting
  # Settles the submission a message received under the service
  # `LifecycleManager` answers, and keeps the answer: a success under
  # `SubmitObjectsResponse` naming its request (chapter 3.6.3 §3.3,
  # `R-LCM-SUC-003`), a failure under `ExceptionResponse` (§3.4), anything else
  # as unreadable — a success is never inferred.
  #
  # The submission is the one the `requestId` names. A response naming none —
  # a failure without one, which `R-LCM-ERR-003` allows under `LCM:ERR:0003`, or a body that cannot
  # be read — settles the one submission still pending when there is only one,
  # provided its sender is the `LCM_PARTY` of the deployment, the `CS-LCM-AP` of
  # §3.6; from any other sender it is kept unattributed.
  class Settle < ApplicationInteractor
    SUCCESS_ACTION = 'SubmitObjectsResponse'.freeze
    FAILURE_ACTION = EbmsAction::EXCEPTION_RESPONSE

    def call
      LcmSubmission.transaction { keep(attributed) }
    # The gateway has erased the message by now: the log is all that is left.
    rescue StandardError => e
      Rails.logger.error(LogLine.t('interactors.declaration_submitting.settle.lost', **log_context,
        error: "#{e.class}: #{e.message}", content: message.lcm_content))
      raise
    end

    private

    def message = context.message

    def body
      return @body if defined?(@body)

      @body = message.lcm_body
    rescue UnreadableMessageError => e
      Rails.logger.warn(LogLine.t('interactors.declaration_submitting.settle.unreadable', **log_context, error: e.message))
      @body = nil
    end

    def keep(submission)
      LcmResponse.create!(submission:, received_at: clock.now, action: message.action, content: message.lcm_content,
        from_lcm_party: from_lcm_party?, **read)

      if submission.nil?
        log_unattributed
      elsif submission.pending?
        submission.settle!(outcome)
      end
    end

    def log_unattributed
      Rails.logger.warn(LogLine.t('interactors.declaration_submitting.settle.unattributed', **log_context,
        sender: LogLine.one_line(message.sender_party_id)))
    end

    def read
      return {} if body.nil?

      { status: body.status, request_id: body.request_id, exceptions: body.exceptions }
    end

    def attributed
      request_id = body&.request_id
      return LcmSubmission.lock.find_by(request_id:) if request_id

      return unless from_lcm_party?

      pending = LcmSubmission.lock.pending.to_a
      pending.sole if pending.one?
    end

    def from_lcm_party?
      return @from_lcm_party if defined?(@from_lcm_party)

      @from_lcm_party = lcm_party.present? && message.sender_party_id == lcm_party
    end

    # A deployment that publishes nothing declares no `LCM_PARTY`: the response
    # is still kept, as sent by another party, rather than lost to the error.
    def lcm_party
      Settings.lcm_party
    rescue ConfigurationError => e
      Rails.logger.warn(LogLine.t('interactors.declaration_submitting.settle.no_lcm_party', **log_context,
        sender: LogLine.one_line(message.sender_party_id), error: e.message))
      nil
    end

    def outcome
      return LcmSubmission::SUCCEEDED if named_success?
      return LcmSubmission::FAILED if failure?

      LcmSubmission::UNREADABLE
    end

    def named_success? = message.action == SUCCESS_ACTION && body&.success? && body.request_id.present?

    def failure? = message.action == FAILURE_ACTION && body&.failure?

    def log_context = { id: context.message_id, action: message.action }
  end
end
