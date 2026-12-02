module Admin
  module FrenchDeclaration
    # France saying no evidence of its own meets a requirement, and taking it
    # back.
    class NoMatchesController < BaseController
      def create
        outcome = keep(DeclarationKeeping::DeclareNoMatch, requirement: requirement.identifier)
        kept(outcome, :'admin.french_declaration.no_matches.create.declared')
      end

      def destroy
        outcome = keep(DeclarationKeeping::WithdrawNoMatch, requirement: requirement.identifier)
        kept(outcome, :'admin.french_declaration.no_matches.destroy.withdrawn')
      end
    end
  end
end
