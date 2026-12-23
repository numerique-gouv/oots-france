module DeclarationSubmitting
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
