module Demo
  # Where the evidence is delivered to the demonstration procedure: the
  # delivery address `Demo::Registrations` registers for it, and the one an
  # external service provider exposes in its place.
  #
  # `ActionController::API` and not `ApplicationController`, for the reason
  # `DomibusNotificationsController` is: the caller is a server, there is no
  # session and therefore no CSRF protection to disable.
  #
  # Authenticated as any service provider authenticates a delivery: by the
  # `Oots-Signature` header `Demo::AuthenticateDelivery` checks. Nothing is kept
  # (OOTS-395 RG17): the user opens the evidence from the request card, for as
  # long as OOTS-France holds it, so there is nothing to file and no exchange to
  # place the delivery against.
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
