class Declaration
  # The requirements the Evidence Broker holds, asked with no parameter
  # (chapter 3.2.4): only their identifiers, each the question of one sweep.
  # A requirement skipped here would leave its French combinations unread.
  class CatalogueParser < ResponseParser
    def requirements = @read

    private

    def read = records(REQUIREMENT).map { |found| required(text(found, './sdg:Identifier'), 'Identifier', owner: 'sdg:Requirement') }
  end
end
