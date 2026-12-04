module DeclarationSubmitting
  # What the directories publish for France, read past the cache, with the one
  # evidence type the administrator adds or changes: a submission replaces
  # everything a member state publishes (chapter 3.6.3 §3.1), so the change
  # leaves inside the rest, as the directories hold it at this instant.
  #
  # `classification` names the type to change; without it, `requirement_id`
  # names the requirement a new type meets alone.
  class Revise < ApplicationInteractor
    def call
      context.declaration = revised(reading.read)
    rescue Declaration::Revision::Refusal => e
      fail_with_error(e.key, errors: e.errors)
    rescue CommonServicesError => e
      fail_with_error(:common_services_refused, errors: [e.message])
    rescue ConfigurationError => e
      fail_with_error(:invalid_configuration, errors: [e.message])
    end

    private

    def reading = context.reading ||= Directories::FrenchDeclaration.new

    def revised(declaration)
      return revision.change(declaration, context.classification) if context.classification

      revision.add(declaration, requirement(declaration))
    end

    def revision
      Declaration::Revision.new(wording: context.wording, uuid:,
        semantic_repository: SemanticRepositoryAsset.base_url(Settings.common_services_environment))
    end

    # Read with France's declaration when one of its procedures rests on it,
    # from the catalogue otherwise.
    def requirement(declaration)
      identifier = context.requirement_id
      found = declaration.requirements.find { |published| published.key == identifier } || reading.requirement(identifier)
      fail_with_error(:unknown_requirement, errors: [identifier]) if found.nil?

      found
    end
  end
end
