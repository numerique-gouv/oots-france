module Admin
  module FrenchDeclaration
    class RequirementsController < BaseController
      def index
        @requirements = DeclaredRequirement.listing(catalogue_requirements, DeclaredRequirement.records)
      end

      def show = render_requirement
    end
  end
end
