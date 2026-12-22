module Demonstration
  module Example
    # The token route the card of the example procedure names: that of the
    # demonstration procedure, under the SIRET of this portal, for its one
    # requirement and the journey its identification opened (OOTS-408 RG27,
    # RG28).
    class TokensController < Admin::Demo::TokensController
      include PublicDemonstration

      private

      def demo_entrance = ::Demo::Entrance::EXAMPLE

      def walked_line? = journey.procedure_code == demo_entrance.procedure_codes.sole

      def requirement_uuid = BaseController::REQUIREMENT_UUID
    end
  end
end
