module Demo
  # Where the evidence is delivered to the demonstration procedure: the address
  # `DONNEES_REQUETEURS` publishes for it — `<URL_OOTS_FRANCE>/demo` — under the
  # path `Directories::EvidenceRequesters` gives a demonstration entry's delivery
  # address, and the one an external service provider exposes in its place.
  #
  # `ActionController::API` and not `ApplicationController`, for the reason
  # `DomibusNotificationsController` is: the caller is a server, there is no
  # session and therefore no CSRF protection to disable.
  #
  # Authenticated as any service provider authenticates a delivery: by the
  # `Oots-Signature` header `Demo::AuthenticateDelivery` checks, before anything
  # is filed. Then guarded by what it knows: a delivery naming an exchange this
  # procedure never opened is refused. Chapter 4.10 §4.1, which is informative,
  # asks only that such an event « is logged for investigation » — refusing it
  # as well is this procedure's own decision, taken so that the refusal is
  # legible from both ends.
  class EvidenceDeliveriesController < ActionController::API
    # A refusal a caller can act on, and one it cannot: an exchange this
    # procedure never opened will not become one, where a delivery carrying no
    # bytes is a call to make again. A key set out of reach is this side's.
    FAILURE_STATUSES = {
      demo_delivery_unauthenticated: :unauthorized,
      demo_delivery_keys_unreachable: :service_unavailable,
      demo_unplaceable: :not_found,
      demo_evidence_empty: :unprocessable_content,
      demo_evidence_untyped: :unsupported_media_type,
    }.freeze

    def create
      result = ReceiveDelivery.call(**delivery)

      return head :created if result.success?

      head FAILURE_STATUSES.fetch(result.error[:key])
    end

    private

    def delivery
      {
        exchange_id: params[:echange],
        conversation_id: params[:conversation],
        signature: request.headers[DeliverySignature::HEADER],
        evidence: request.raw_post,
        mime_type: request.media_type,
      }
    end
  end
end
