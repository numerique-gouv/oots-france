module Directories
  # The requirements the Evidence Broker publishes, as France's declaration
  # holds one: a requirement enters the base under the identifier, names and
  # descriptions published here (R-EB-SUB-C012, « listed in the
  # EvidenceBroker »), never typed by hand.
  #
  # Asked of France's instance, which is the one a submission goes to, and
  # through the cache: the console reads it at each page that lists or offers
  # requirements, which `Directories::FrenchDeclaration` does not — it sweeps
  # past the cache to compare.
  class RequirementCatalogue
    def initialize(evidence_broker: nil)
      @evidence_broker = evidence_broker || EvidenceBrokerClient.new(
        query: CommonServicesQuery.new(CommonServicesInstance::EVIDENCE_BROKER,
          instance: CommonServicesInstance.new(CommonServicesInstance::EVIDENCE_BROKER, country: Declaration::COUNTRY)),
      )
    end

    def requirements
      @requirements ||= @evidence_broker.requirements.uniq(&:id).map do |published|
        Declaration::Requirement.new(identifier: published.id, names: published.descriptions, descriptions: published.details)
      end
    end

    def find(identifier) = requirements.find { |requirement| requirement.identifier == identifier }
  end
end
