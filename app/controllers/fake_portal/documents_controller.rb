module FakePortal
  # Where the evidence is delivered to the fake portal: checked as any service
  # provider checks it, and dropped — the fake portal has nothing to do with it.
  class DocumentsController < ActionController::API
    def create
      Demo::DeliverySignatureVerifier.new.call(request.headers['Oots-Signature'], body: request.raw_post,
        exchange_id: params[:echange], conversation_id: params[:conversation])
      head :ok
    rescue Demo::DeliverySignatureVerifier::Refused
      head :unauthorized
    end
  end
end
