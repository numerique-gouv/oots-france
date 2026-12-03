module DeclarationSubmitting
  # What the directories the deployment reads publish for France once a
  # submission succeeded, read past the cache and set against what was
  # submitted, object by object.
  class Reread < ApplicationInteractor
    def call
      context.difference = context.declaration.difference(reading.read)
    rescue CommonServicesError => e
      fail_with_error(:common_services_refused, errors: [e.message])
    rescue ConfigurationError => e
      fail_with_error(:invalid_configuration, errors: [e.message])
    end

    private

    def reading = context.reading ||= Directories::FrenchDeclaration.new
  end
end
