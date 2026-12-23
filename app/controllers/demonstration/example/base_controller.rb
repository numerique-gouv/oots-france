module Demonstration
  module Example
    # What must differ from one portal to the other is asked of `demo_entrance`,
    # `example_form_class` or `demo_path`, never named: the simulated Belgian portal is these
    # controllers under another entrance.
    class BaseController < ApplicationController
      include ChosenLanguage
      include ReadsDemoJourney

      # « Proof of tertiary education qualification », which France declares under `AM1`. The same
      # identifier in every environment of the Semantic Repository; only its host differs.
      REQUIREMENT_UUID = '5247bb6b-6bec-43fd-9b2e-f99be2dbae39'.freeze

      DIPLOMA_COUNTRY = 'BE'.freeze

      layout 'example_procedure'

      helper_method :example_form_class, :procedure, :card_country

      private

      def demo_entrance = ::Demo::Entrance::EXAMPLE

      def example_form_class = ExampleApplicationForm

      def procedure = demo_entrance.procedure_codes.sole

      def card_country = DIPLOMA_COUNTRY

      def walked_line? = journey.procedure_code == procedure

      def require_journey
        redirect_to demo_path(:root) unless journey_held? && walked_line?
      end

      def demo_sign_out_path = (demo_path(:identification) if journey_held? && walked_line?)

      def requirement_url
        "#{SemanticRepositoryAsset.base_url(Settings.common_services_environment)}/requirements/#{REQUIREMENT_UUID}"
      end
    end
  end
end
