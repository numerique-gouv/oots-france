# What France declares to the Evidence Broker and the Data Service Directory,
# held as one set: chapter 3.6.3 §3.1 has a submission replace everything a
# member state published — « A submission contains a complete, internally
# consistent set of data. It is not possible to incrementally submit objects
# using a series of submissions. »
#
# One collection per object the combined submission carries (chapters 3.2.5
# §5.2 and 3.1.6 §6.3), each object linked to the others by what identifies it
# in the directories — a requirement's address, an evidence type's
# classification, a provider's identifier and scheme —, never by the
# `registry_object_id` the base gives it: chapters 3.2.4 and 3.1.4 give each
# object of an answer an `id` and promise nothing of it staying the same, so
# only the business identifier compares the base with what the directories
# publish.
#
# A value that never touches the base, except to be loaded from it and
# persisted to it: `scripts/validate_schematron.sh` renders a submission from
# one on a runner without a database.
class Declaration < Data.define(:reference_frameworks, :requirements, :evidence_type_lists, :evidence_types,
  :data_services, :evidence_providers, :access_services)
  COUNTRY = 'FR'.freeze

  # In the order of the combined example of chapter 3.6.3, which the message
  # follows; the reading of a base and a difference follow it too.
  KINDS = %i[evidence_types evidence_type_lists requirements reference_frameworks evidence_providers access_services
             data_services].freeze

  # What the combined submission demands and a declaration may lack: an element
  # of one object, or an object of one kind.
  Missing = Data.define(:kind, :key, :element, :rule) do
    def to_s = "#{[kind, Array(key).join(' ').presence, element].compact.join(' / ')} (#{rule})"
  end

  # What every object of the declaration shares: what it says once the base's
  # identifier is set aside, and what the submission demands of it.
  module Entry
    def initialize(registry_object_id: nil, **) = super

    def published = to_h.except(:registry_object_id)

    # What the combined submission demands of this object and it lacks;
    # `types` are the declaration's evidence types, by classification.
    def missing(_types) = []
  end

  ReferenceFramework = Data.define(:registry_object_id, :identifier, :titles, :descriptions, :procedure_code,
    :country, :requirements) do
    include Entry

    def initialize(requirements:, **) = super(requirements: requirements.uniq.sort, **)

    def key = identifier

    # R-LCM-SUB-S069 and S070, both FATAL.
    def missing(_types)
      [
        (Missing.new(:reference_frameworks, key, 'sdg:RelatedTo', 'R-LCM-SUB-S069') if procedure_code.blank?),
        (Missing.new(:reference_frameworks, key, 'sdg:Jurisdiction', 'R-LCM-SUB-S070') if country.blank?),
      ].compact
    end
  end

  Requirement = Data.define(:registry_object_id, :identifier, :names, :descriptions) do
    include Entry

    def key = identifier
  end

  # A combination: the evidence types that together meet one requirement in
  # France, or `NoMatch` with none (chapter 3.2.5 §5.4.2).
  EvidenceTypeList = Data.define(:registry_object_id, :identifier, :names, :match_type, :match_descriptions,
    :country, :requirement, :evidence_types) do
    include Entry

    def initialize(evidence_types:, **) = super(evidence_types: evidence_types.uniq.sort, **)

    def key = identifier
  end

  # `distributions` are the `sdg:StructuredEvidenceTypeDistribution`s, each a
  # `{ 'format' =>, 'conforms_to' => }`.
  EvidenceType = Data.define(:registry_object_id, :classification, :titles, :descriptions, :distributions) do
    include Entry

    def key = classification

    def conforms_to = distributions.filter_map { |distribution| distribution['conforms_to'] }

    # R-EB-SUB-C049 (FATAL): « A value for ConformsTo MUST be provided ».
    def missing(_types)
      distributions.reject { |distribution| distribution['conforms_to'].present? }.map do |distribution|
        Missing.new(:evidence_types, key, "sdg:ConformsTo (#{distribution['format']})", 'R-EB-SUB-C049')
      end
    end
  end

  # `distributions` are the `sdg:DistributedAs`, each a
  # `{ 'format' =>, 'languages' => [], 'conforms_to' => }`; `evidence_provider`
  # and `access_service` the `[scheme_id, identifier]` of each.
  class DataService < Data.define(:registry_object_id, :identifier, :evidence_type, :titles, :descriptions,
    :distributions, :level_of_assurance, :notes, :evidence_provider, :access_service)
    include Entry

    # R-DSD-SUB_RF-C038 and C040 (FATAL): a structured distribution names its
    # data model, unless the service also delivers another format of
    # OOTSMediaTypes — a PDF, an image.
    CONFORMANCE_RULES = { 'application/xml' => 'R-DSD-SUB_RF-C038', 'application/json' => 'R-DSD-SUB_RF-C040' }.freeze

    def key = identifier

    # R-LCM-SUB-S100 (FATAL), then the data model of each structured
    # distribution, which R-LCM-SUB-S102 and S103 (FATAL) want published by the
    # evidence type as well, in the same format.
    def missing(types)
      return [Missing.new(:data_services, key, 'sdg:DistributedAs', 'R-LCM-SUB-S100')] if distributions.empty?

      distributions.flat_map { |distribution| missing_conformance(distribution, types[evidence_type]) }
    end

    private

    def missing_conformance(distribution, published_type)
      format, conforms_to = distribution.values_at('format', 'conforms_to')
      return missing_data_model(format) if conforms_to.blank?
      return [] if published_type.nil? || published_type.distributions.include?('format' => format, 'conforms_to' => conforms_to)

      rule = published_type.conforms_to.include?(conforms_to) ? 'R-LCM-SUB-S103' : 'R-LCM-SUB-S102'
      [Missing.new(:evidence_types, published_type.key, "sdg:StructuredEvidenceTypeDistribution (#{format}, #{conforms_to})", rule)]
    end

    def missing_data_model(format)
      return [] unless structured_alone?

      [Missing.new(:data_services, key, "sdg:ConformsTo (#{format})", CONFORMANCE_RULES.fetch(format))]
    end

    def structured_alone? = distributions.all? { |distribution| CONFORMANCE_RULES.key?(distribution['format']) }
  end

  # `address` holds the lines of `sdg:Address`, by element name.
  class EvidenceProvider < Data.define(:registry_object_id, :identifier, :scheme_id, :names, :address, :country)
    include Entry

    # In the order of `sdg:AddressType` in the SDG schema.
    ADDRESS_LINES = %w[FullAddress LocatorDesignator PostCode PostCityName Thoroughfare AdminUnitLevel1 AdminUnitLevel2].freeze

    def key = [scheme_id, identifier]
  end

  AccessService = Data.define(:registry_object_id, :identifier, :scheme_id, :names, :conforms_to) do
    include Entry

    def key = [scheme_id, identifier]
  end

  # R-LCM-SUB-S060, S061, S062, S066 and S068 (FATAL): a submission carries at
  # least one object of each of these kinds.
  REQUIRED_KINDS = {
    evidence_providers: 'R-LCM-SUB-S060', data_services: 'R-LCM-SUB-S061', access_services: 'R-LCM-SUB-S062',
    evidence_type_lists: 'R-LCM-SUB-S066', reference_frameworks: 'R-LCM-SUB-S068',
  }.freeze

  # The declaration the base holds.
  def self.load = new(**KINDS.index_with { |kind| Declared.model(kind).for_declaration.map(&:to_declaration) })

  def self.kept? = KINDS.any? { |kind| Declared.model(kind).exists? }

  def entries = KINDS.flat_map { |kind| public_send(kind) }

  # What the combined submission demands and this declaration lacks — what
  # chapter 3.6.3 would refuse, named object by object rather than discovered
  # in a validation report.
  def missing
    types = evidence_types.index_by(&:key)

    [
      *REQUIRED_KINDS.filter_map { |kind, rule| Missing.new(kind, nil, nil, rule) if public_send(kind).empty? },
      *entries.flat_map { |entry| entry.missing(types) },
    ].uniq
  end

  # What a submission of this declaration would change in what `published`
  # holds, object by object and by business identifier.
  def difference(published) = Difference.between(published, self)

  # Writes the declaration into an empty base, the base giving each object its
  # `registry_object_id`.
  def persist! = ActiveRecord::Base.transaction { Declared.write(self) }
end
