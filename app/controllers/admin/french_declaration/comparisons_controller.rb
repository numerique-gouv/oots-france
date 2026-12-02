module Admin
  module FrenchDeclaration
    # The comparison with what the directories publish, launched in the
    # background: it sweeps the catalogue requirement by requirement, too long
    # for a request.
    class ComparisonsController < BaseController
      def create
        notice = CompareDeclarationJob.perform_later ? :'admin.french_declaration.comparisons.create.launched' : :'admin.french_declaration.comparisons.create.already_running'

        redirect_back_or_to admin_french_declaration_root_path, notice:, status: :see_other
      end
    end
  end
end
