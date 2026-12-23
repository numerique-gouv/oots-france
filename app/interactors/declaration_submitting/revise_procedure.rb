module DeclarationSubmitting
  # A submission replaces everything a member state publishes (chapter 3.6.3
  # §3.1). A requirement the procedure comes to rest on enters the message as
  # the Evidence Broker publishes it (`R-LCM-SUB-S071`).
  class ReviseProcedure < ApplicationInteractor
    include RevisesFrenchDeclaration

    private

    def revised(declaration)
      requirements = context.wording[:requirements].map { |identifier| published_requirement(declaration, identifier) }
      revision = Declaration::ProcedureRevision.new(wording: context.wording, uuid:)
      return revision.change(declaration, context.procedure_id, requirements) if context.procedure_id

      revision.add(declaration, requirements)
    end
  end
end
