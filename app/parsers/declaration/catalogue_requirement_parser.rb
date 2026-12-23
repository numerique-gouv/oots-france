class Declaration
  class CatalogueRequirementParser < EvidenceTypesParser
    private

    def read
      super
      Array(requirement)
    end
  end
end
