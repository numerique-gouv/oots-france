module DeclarationSubmitting
  # A submission replaces everything a member state publishes (chapter 3.6.3
  # §3.1), so the change leaves inside the rest, as the directories hold it at
  # this instant.
  class Revise < ApplicationInteractor
    include RevisesFrenchDeclaration

    private

    def revised(declaration)
      return revision.change(declaration, context.classification) if context.classification

      added(declaration, published_requirement(declaration, context.requirement_id))
    end

    def added(declaration, requirement)
      return revision.reuse(declaration, requirement, context.reused, name: context.reused_name) if context.reused

      revision.add(declaration, requirement)
    end

    def revision
      Declaration::Revision.new(wording: context.wording, uuid:,
        semantic_repository: SemanticRepositoryAsset.base_url(Settings.common_services_environment))
    end
  end
end
