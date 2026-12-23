class DirectoryQueryComponent < ViewComponent::Base
  QUERIES = {
    requirements: EvidenceBrokerClient::REQUIREMENTS_QUERY,
    evidence_types: EvidenceBrokerClient::EVIDENCE_TYPES_QUERY,
    data_services: DataServiceDirectoryClient::DATA_SERVICES_QUERY,
  }.freeze

  # `accept_version` is sent as a header and not as a parameter (chapter 3.6.2
  # §2.6).
  Asked = Data.define(:address, :parameters, :accept_version) do
    def initialize(accept_version:, parameters: {}, address: nil)
      super(address:, accept_version:, parameters: parameters.compact_blank)
    end
  end

  def initialize(query:, asked: nil, accept_version: nil, parameters: {}, identifiers: {}, embedded: false)
    @query_id = QUERIES.fetch(query)
    @asked = asked || [Asked.new(accept_version:, parameters:)]
    @identifiers = identifiers.compact_blank
    @embedded = embedded
    super()
  end

  attr_reader :query_id, :asked, :identifiers

  def classes = @embedded ? %w[card-list__query] : %w[fr-mt-10w]
end
