module Demonstration
  module Example
    class HomeController < BaseController
      def show
        return redirect_to(demo_path(:application)) if journey_held? && walked_line?

        @france_connect_instances = Settings.france_connect_instances
      end
    end
  end
end
