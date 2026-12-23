module Admin
  module Demo
    # The token route of each requirement's request card: `{}` asks a beneficiary token,
    # `{ "exchange": … }` a call token. A call token reads only an exchange this journey opened on
    # this card: chapter 1 §4.2 makes
    # the evidence available « to the specific procedure end-user that issued the query for those
    # evidences ».
    #
    # No CSRF token: the loader, written for any portal, posts JSON with the page's cookies and
    # knows nothing of Rails' token. What stands for it is what the browser alone writes of the
    # call's provenance — `Origin`, or where a browser leaves it out `Sec-Fetch-Site`, which no
    # script can set — and which must name the page itself (OWASP's CSRF cheat sheet, « Verifying
    # Origin With Standard Headers » and « Fetch Metadata headers »); a call saying neither is
    # refused as any forged one.
    #
    # `::Demo::` and not `Demo::`: this file lives in `Admin::Demo`, which would otherwise answer
    # for the name.
    class TokensController < Admin::BaseController
      include ReadsDemoJourney

      def create
        return head(:unauthorized) unless journey_held? && walked_line?
        return head(:not_found) unless requirement_uuid.match?(SemanticRepositoryAsset::UUID)

        answer
      rescue DemoContractError, Faraday::Error, UnusableKeySetError => e
        Rails.logger.warn(LogLine.t('controllers.admin.demo.tokens.unavailable', error: e.message))
        head :service_unavailable
      end

      private

      def requirement_uuid = params[:requirement].to_s

      def verified_request? = super || (request.media_type == 'application/json' && from_the_page_itself?)

      def from_the_page_itself?
        return request.origin == request.base_url if request.origin

        request.headers['Sec-Fetch-Site'] == 'same-origin'
      end

      def answer
        body = asked or return head(:bad_request)
        exchange = body['exchange'].to_s.presence
        token = exchange ? call_token(exchange) : beneficiary_token
        token ? render(json: { token: }) : head(:forbidden)
      end

      def asked
        body = JSON.parse(request.raw_post.presence || '{}')
        body.is_a?(Hash) ? body : {}
      rescue JSON::ParserError
        nil
      end

      def reference = ::Demo::Request.reference(journey_id: journey.id, requirement_uuid:)

      def beneficiary_token
        ::Demo::BeneficiaryTokenWriter.new(key_set_url: PublicAddress.key_set).call(identity, requester_id:, reference:)
      end

      def call_token(exchange_id)
        return unless exchange_id.match?(Card::Request::EXCHANGE_ID)

        token = sealed(exchange_id)
        placed = ::Demo::PlaceExchange.call(exchange_id:, token:, journey_id: journey.id, requirement_uuid:).placed
        return token if placed

        Rails.logger.warn(LogLine.t('controllers.admin.demo.tokens.foreign', exchange: exchange_id))
        nil
      end

      def sealed(exchange_id) = ::Demo::CallTokenWriter.new.call(exchange_id, requester_id:)

      def requester_id = demo_entrance.requester_id
    end
  end
end
