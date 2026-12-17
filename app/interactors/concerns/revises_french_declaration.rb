# What the two revisions the console saves share: the reading of what the
# directories publish for France, past the cache, the requirement a revision
# points to, read with that declaration or from the catalogue, and what a
# refusal becomes. Included by `DeclarationSubmitting::Revise` and
# `DeclarationSubmitting::ReviseProcedure`, which say how they `revised` it.
module RevisesFrenchDeclaration
  def call
    revising { context.declaration = revised(reading.read) }
  end

  private

  def revising
    yield
  rescue Declaration::Revision::Refusal => e
    fail_with_error(e.key, errors: e.errors)
  rescue CommonServicesError => e
    fail_with_error(:common_services_refused, errors: [e.message])
  rescue ConfigurationError => e
    fail_with_error(:invalid_configuration, errors: [e.message])
  end

  def reading = context.reading ||= Directories::FrenchDeclaration.new

  # Read with France's declaration when it already carries it, from the
  # catalogue otherwise.
  def published_requirement(declaration, identifier)
    found = declaration.requirements.find { |published| published.key == identifier } || reading.requirement(identifier)
    fail_with_error(:unknown_requirement, errors: [identifier]) if found.nil?

    found
  end
end
