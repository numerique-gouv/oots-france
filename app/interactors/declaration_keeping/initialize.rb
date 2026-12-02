module DeclarationKeeping
  # Starts France's declaration from what the directories publish for it, and
  # says what a submission would demand that they do not.
  #
  # Once only: the base becomes the source from then on, and a second reading
  # of the directories must not erase it by mistake.
  class Initialize < ApplicationInteractor
    def call
      fail_with_error(:declaration_already_kept) if Declaration.kept?

      declaration = reading.read
      declaration.persist!
      context.kept = declaration.entries.any?
      context.missing = declaration.missing
    rescue CommonServicesError, ConfigurationError => e
      fail_with_error(:common_services_refused, errors: [e.message])
    end

    private

    def reading = context.reading ||= Directories::FrenchDeclaration.new
  end
end
