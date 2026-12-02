module Admin
  module FrenchDeclaration
    # The provider and the access point France declares, read and never
    # written here: France has one of each.
    class PartiesController < BaseController
      def show
        @providers = Declared::EvidenceProvider.order(:id).to_a
        @access_services = Declared::AccessService.order(:id).to_a
      end
    end
  end
end
