module EvidenceProvision
  class RecallSecondRequest < ApplicationInteractor
    def call
      session = PreviewSession.find_by(id: context.preview_session_id)
      return unrecalled if session&.second_request.nil?

      context.preview_session = session
      recall(RetrievedMessageParser.new(session.second_request), session.second_message_id)
    end

    private

    def unrecalled
      Rails.logger.warn(LogLine.t('interactors.evidence_provision.recall_second_request.nothing_held',
        id: context.preview_session_id))
      context.fail!
    end

    def recall(message, message_id)
      context.message = message
      context.message_id = message_id
      context.exchange = correlated(message)
    end

    def correlated(message)
      Exchange.correlate(exchange_id: message.exchange_id, request_id: readable { message.body.request_id })
    end
  end
end
