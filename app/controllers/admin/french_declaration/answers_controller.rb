module Admin
  module FrenchDeclaration
    # An evidence type already declared, meeting a requirement alone or no
    # longer meeting it.
    class AnswersController < BaseController
      def create
        evidence_type = Declared::EvidenceType.find(params.expect(:evidence_type_id))
        outcome = keep(DeclarationKeeping::AnswerAlone, requirement: requirement.identifier, evidence_type:)
        kept(outcome, :'admin.french_declaration.answers.create.answered')
      end

      def destroy
        evidence_type = Declared::EvidenceType.find(params.expect(:id))
        pruning = Declared::Pruning.new(requirement.lists_alone(evidence_type))
        return confirm_detachment(evidence_type, pruning.departing_types) if pruning.departing? && !confirmed?

        outcome = keep(DeclarationKeeping::DetachEvidenceType, requirement: requirement.identifier, evidence_type:)
        kept(outcome, :'admin.french_declaration.answers.destroy.detached')
      end

      private

      def confirm_detachment(evidence_type, departing)
        confirm(title: t('admin.french_declaration.answers.destroy.confirm', name: evidence_type.label, requirement: requirement.label),
          departing:, url: admin_french_declaration_requirement_answer_path(requirement.uuid, evidence_type))
      end
    end
  end
end
