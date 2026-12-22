module Demonstration
  module Example
    # The example procedure (OOTS-408): the portal of a fictitious French
    # authority, where a graduate of another member state asks for the
    # recognition of their qualifications and has their diploma retrieved
    # through OOTS. A service provider like any other: it places the request
    # card under a registration of its own, `Demo::Entrance::EXAMPLE`, and
    # learns of an exchange only what the requester contract answers it.
    #
    # Its own header and footer, where the walk of the demonstration has the
    # public site's: what a visitor sees is a procedure, not OOTS-France.
    #
    # What must differ from one portal to the other is asked of
    # `demo_entrance`, `example_form_class` or `demo_path`, never named: the
    # simulated Belgian portal (OOTS-409) is these controllers under another
    # entrance.
    class BaseController < ApplicationController
      include ChosenLanguage
      include ReadsDemoJourney

      # « Proof of tertiary education qualification », which France declares
      # under `AM1` (OOTS-433). The same identifier in every environment of
      # the Semantic Repository; only its host differs.
      REQUIREMENT_UUID = '5247bb6b-6bec-43fd-9b2e-f99be2dbae39'.freeze

      # The country the card of the example opens on, to show what `country`
      # does; the user may choose another (OOTS-493 RG13). The simulated
      # Belgian portal names none: its graduate's diploma is French.
      DIPLOMA_COUNTRY = 'BE'.freeze

      layout 'example_procedure'

      helper_method :example_form_class, :procedure, :card_country

      private

      def demo_entrance = ::Demo::Entrance::EXAMPLE

      def example_form_class = ExampleApplicationForm

      def procedure = demo_entrance.procedure_codes.sole

      def card_country = DIPLOMA_COUNTRY

      # The journey opened by the identification of this portal plays its
      # procedure, and no line the visitor chose.
      def walked_line? = journey.procedure_code == procedure

      def require_journey
        redirect_to demo_path(:root) unless journey_held? && walked_line?
      end

      def demo_sign_out_path = (demo_path(:identification) if journey_held? && walked_line?)

      # The address of the requirement as the Evidence Broker publishes it,
      # which the contract wants whole (`requirementId`).
      def requirement_url
        "#{SemanticRepositoryAsset.base_url(Settings.common_services_environment)}/requirements/#{REQUIREMENT_UUID}"
      end
    end
  end
end
