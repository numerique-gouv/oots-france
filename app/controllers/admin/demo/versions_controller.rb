module Admin
  module Demo
    class VersionsController < Admin::BaseController
      include ReadsDemoJourney

      def index
        @specifications = EdmSpecification::SPOKEN
      end
    end
  end
end
