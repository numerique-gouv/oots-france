module Demo
  # Checks that a delivery comes from OOTS-France before anything of it is
  # filed, as a service provider would, through `DeliverySignatureVerifier`:
  # this procedure files nothing it cannot attribute to OOTS-France.
  class AuthenticateDelivery < ApplicationInteractor
    def call
      return refuse(LogLine.t('interactors.demo.authenticate_delivery.unsigned', exchange:)) if context.signature.blank?

      verify
    rescue DeliverySignatureVerifier::Refused => e
      refuse(LogLine.t('interactors.demo.authenticate_delivery.unverified', exchange:, error: e.message))
    # Unreachable or unreadable, the key set is this side's to fix, and the
    # sender is told so by the status.
    rescue Faraday::Error, UnusableKeySetError => e
      unreachable(e)
    end

    private

    # A delivery naming nothing is the one worth reading in the log.
    def exchange = context.exchange_id.presence || I18n.t('interactors.demo.unnamed')

    def refuse(line)
      Rails.logger.warn(line)

      fail_with_error(:demo_delivery_unauthenticated)
    end

    def unreachable(error)
      Rails.logger.error(LogLine.t('interactors.demo.authenticate_delivery.keys_unreachable', error: error.message))

      fail_with_error(:demo_delivery_keys_unreachable, errors: [error.message])
    end

    def verify
      delivered = context

      verifier.call(delivered.signature, body: delivered.evidence.to_s, exchange_id: delivered.exchange_id,
        conversation_id: delivered.conversation_id)
    end

    def verifier = context.delivery_verifier ||= DeliverySignatureVerifier.new
  end
end
