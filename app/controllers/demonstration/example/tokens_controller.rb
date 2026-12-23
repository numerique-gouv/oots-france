module Demonstration
  module Example
    class TokensController < Admin::Demo::TokensController
      include PublicDemonstration

      private

      def demo_entrance = ::Demo::Entrance::EXAMPLE

      def walked_line? = journey.procedure_code == demo_entrance.procedure_codes.sole

      def requirement_uuid = BaseController::REQUIREMENT_UUID
    end
  end
end
