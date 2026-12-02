class Declaration
  # The complete requirements of the Evidence Broker, asked with no parameter —
  # `return-incomplete` defaults to false, and a draft cannot be asked for its
  # evidence types anyway (chapter 3.2.4 §4.2): only their identifiers, each
  # the question of one sweep.
  # A requirement skipped here would leave its French combinations unread.
  class CatalogueParser < ResponseParser
    def requirements = @read

    private

    def read = records(REQUIREMENT).map { |found| required(text(found, './sdg:Identifier'), 'Identifier', owner: 'sdg:Requirement') }
  end
end
