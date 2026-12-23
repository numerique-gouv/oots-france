module Demo
  class EvidenceDeliveriesController < ActionController::API
    FAILURE_STATUSES = {
      demo_delivery_unauthenticated: :unauthorized,
      demo_delivery_keys_unreachable: :service_unavailable,
    }.freeze

    def create
      result = AuthenticateDelivery.call(**delivery)

      return head :ok if result.success?

      head FAILURE_STATUSES.fetch(result.error[:key])
    end

    private

    def delivery
      {
        exchange_id: params[:exchange],
        conversation_id: params[:conversation],
        signature: request.headers[DeliverySignature::HEADER],
        evidence: request.raw_post,
      }
    end
  end
end
