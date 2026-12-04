class Declaration
  # One requirement as the catalogue publishes it, whoever declares it: the
  # evidence types query asked without a country, whose answer may carry no
  # French combination at all and is read all the same.
  class CatalogueRequirementParser < EvidenceTypesParser
    private

    def read
      super
      Array(requirement)
    end
  end
end
