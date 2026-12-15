module FakePortal
  # Where the evidence is delivered to the fake portal: checked as any service
  # provider checks it, and dropped — the fake portal has nothing to do with it.
  class DocumentsController < ActionController::API
    def create
      verify
      head :ok
    rescue Demo::DeliverySignatureVerifier::Refused => e
      Rails.logger.warn(LogLine.t('controllers.fake_portal.documents.refused', error: e.message))
      head :unauthorized
    end

    private

    def verify
      Demo::DeliverySignatureVerifier.new(key_set_url: PublicAddress.key_set).call(request.headers['Oots-Signature'], body: request.raw_post,
        exchange_id: params[:exchange], conversation_id: params[:conversation])
    end
  end
end
