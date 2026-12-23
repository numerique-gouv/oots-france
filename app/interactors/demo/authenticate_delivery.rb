module Demo
  class AuthenticateDelivery < ApplicationInteractor
    def call
      return refuse(LogLine.t('interactors.demo.authenticate_delivery.unsigned', exchange:)) if context.signature.blank?

      verify
    rescue DeliverySignatureVerifier::Refused => e
      refuse(LogLine.t('interactors.demo.authenticate_delivery.unverified', exchange:, error: e.message))
    rescue Faraday::Error, UnusableKeySetError => e
      unreachable(e)
    end

    private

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

    def verifier = context.delivery_verifier ||= DeliverySignatureVerifier.new(key_set_url: PublicAddress.key_set)
  end
end
