module FakePortal
  # The token route of the fake portal — OOTS-351 RG6 and RG7 —, which the loader calls
  # with the page's cookies: `{}` asks a beneficiary token, `{ "exchange": … }`
  # a call token reading that exchange alone. Behind the cookie the portal's
  # page sets, a fixed identity — the student France itself matches —; without
  # it, `401`, as a real portal answers once its session expired.
  #
  # `ActionController::API`: a JSON route a script of the same origin calls,
  # with no form and no page.
  class TokensController < ActionController::API
    include ActionController::Cookies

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
