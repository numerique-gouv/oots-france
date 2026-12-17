module DeclarationSubmitting
  # What the directories publish for France, read past the cache, with the one
  # procedure the administrator adds or changes, as `Revise` does for an
  # evidence type (chapter 3.6.3 §3.1).
  #
  # `procedure_id` names the procedure declaration to change; without it, one
  # is added. Each requirement the wording names is read with the declaration
  # or from the catalogue: a requirement the procedure comes to rest on enters
  # the message as the Evidence Broker publishes it (`R-LCM-SUB-S071`).
  class ReviseProcedure < ApplicationInteractor
    include RevisesFrenchDeclaration

    def call
      revising { context.declaration = revised(reading.read) }
    end

    private

    def revised(declaration)
      requirements = context.wording[:requirements].map { |identifier| published_requirement(declaration, identifier) }
      revision = Declaration::ProcedureRevision.new(wording: context.wording, uuid:)
      return revision.change(declaration, context.procedure_id, requirements) if context.procedure_id

      revision.add(declaration, requirements)
    end
  end
end
