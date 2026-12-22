module Demonstration
  module Example
    # The home of the procedure: what it is for, the evidence it asks, and a
    # sign-in button per FranceConnect+ the deployment declares. A visitor
    # already identified here goes on to the form.
    class HomeController < BaseController
      def show
        return redirect_to(demonstration_example_application_path) if journey_held? && walked_line?

        @france_connect_instances = Settings.france_connect_instances
      end
    end
  end
end
