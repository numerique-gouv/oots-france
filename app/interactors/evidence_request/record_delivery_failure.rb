module EvidenceRequest
  # An attempt refused for the configuration of the correspondent's access point
  # closes the exchange at once, as a presumption: retrying will not help until
  # someone corrects that configuration, and the user should read the failure
  # in seconds rather than after the gateway's retries. Any other refusal waits
  # for the gateway's verdict, which then closes the exchange as a fact — and
  # replaces a presumption, the sweep's included.
  class RecordDeliveryFailure < ApplicationInteractor
    def call
      exchange = submitted_exchange

      return note(:unknown) if exchange.nil?
      return note(:ignored, exchange: exchange.exchange_id) if exchange.settled? && !exchange.presumed?

      gave_up? ? exchange.undelivered!(cause) : weigh_refusal(exchange)
    end

    private

    # Every exchange France answers, and every one not yet submitted, carries no
    # request identifier: a notification naming none designates none of them.
    def submitted_exchange
      Exchange.find_by(request_message_id: context.message_id) if context.message_id.present?
    end

    def gave_up? = context.status == PushNotificationParser::SEND_FAILURE

    def weigh_refusal(exchange)
      return if exchange.presumed?

      error = cause
      exchange.refused_by_access_point!(error) if error&.configuration_refusal?
    end

    def cause
      gateway.message_errors(context.message_id).cause
    rescue Faraday::Error, UnreadableMessageError => e
      Rails.logger.error(LogLine.t('interactors.evidence_request.record_delivery_failure.unreadable',
        id: context.message_id, error: "#{e.class}: #{e.message}"))
      nil
    end

    def note(key, **details)
      Rails.logger.warn(LogLine.t("interactors.evidence_request.record_delivery_failure.#{key}",
        id: context.message_id, status: context.status, **details))
    end
  end
end
