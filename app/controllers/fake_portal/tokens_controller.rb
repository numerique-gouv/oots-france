module FakePortal
  class TokensController < ActionController::API
    include ActionController::Cookies

    # The student France itself matches.
    IDENTITY = { given_name: 'Jacques', family_name: 'Martin', birthdate: '2004-01-01',
                 level_of_assurance: 'Substantial', gender: 'male', place_of_birth: '75102' }.freeze

    def create
      return head(:unauthorized) if cookies[FakePortalController::SESSION].blank?

      exchange_id = asked_exchange
      render json: { token: exchange_id ? call_token(exchange_id) : beneficiary_token }
    rescue JSON::ParserError
      head :bad_request
    end

    private

    def asked_exchange
      body = JSON.parse(request.raw_post.presence || '{}')
      body['exchange'].to_s.presence if body.is_a?(Hash)
    end

    def beneficiary_token
      Demo::BeneficiaryTokenWriter.new(key_set_url: PublicAddress.key_set)
        .call(Demo::UserIdentity.new(IDENTITY), requester_id: FakePortalController::SIRET)
    end

    def call_token(exchange_id) = Demo::CallTokenWriter.new.call(exchange_id, requester_id: FakePortalController::SIRET)
  end
end
