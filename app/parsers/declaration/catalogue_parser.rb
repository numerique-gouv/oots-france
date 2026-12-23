class Declaration
  # Asked with no parameter: `return-incomplete` defaults to false, and a draft
  # cannot be asked for its evidence types anyway (chapter 3.2.4 §4.2).
  class CatalogueParser < ResponseParser
    def requirements = @read

    private

    def read = records(REQUIREMENT).map { |found| identifier(found, owner: 'sdg:Requirement') }
  end
end
