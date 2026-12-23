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

  def published_requirement(declaration, identifier)
    found = declaration.requirements.find { |published| published.key == identifier } || reading.requirement(identifier)
    fail_with_error(:unknown_requirement, errors: [identifier]) if found.nil?

    found
  end
end
