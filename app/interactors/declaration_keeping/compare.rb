module DeclarationKeeping
  # What a submission of the base's declaration would change in what the
  # directories publish for France — or no difference at all, not even an empty
  # one, when a directory could not say what it publishes.
  class Compare < ApplicationInteractor
    # An empty base would read as France withdrawing everything it publishes.
    def call
      fail_with_error(:declaration_not_kept) unless Declaration.kept?

      context.difference = Declaration.load.difference(reading.read)
    rescue CommonServicesError, ConfigurationError => e
      fail_with_error(:common_services_refused, errors: [e.message])
    end

    private

    def reading = context.reading ||= Directories::FrenchDeclaration.new
  end
end
