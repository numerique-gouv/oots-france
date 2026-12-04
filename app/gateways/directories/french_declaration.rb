module Directories
  # What the directories the deployment queries publish for France, read as a
  # `Declaration`: what a submission would replace (chapter 3.6.3 §3.1), and
  # what `declaration:submit` submits.
  #
  # No query of the Evidence Broker starts from a provider country, so its
  # combinations are swept requirement by requirement across the catalogue, and
  # the Data Service Directory asked once per evidence type a French combination meets.
  # `EB:ERR:0001` and `DSD:ERR:0001` say that nothing is published there; any
  # other refusal, and any outage, is raised naming the directory and the
  # question — a reading believed empty would have France withdraw everything.
  #
  # Read past the cache, for the same reason; and from France's instances
  # whatever country the deployment's queries default to, the catalogue naming
  # none — another instance's catalogue would leave France's requirements
  # unswept.
  class FrenchDeclaration
    COUNTRY = Declaration::COUNTRY

    # `fresh: false` for what a page only shows, read through the cache like
    # the rest of the console.
    def initialize(evidence_broker: nil, data_service_directory: nil, fresh: true)
      @fresh = fresh
      @evidence_broker = evidence_broker || EvidenceBrokerClient.new(query: french_query(CommonServicesInstance::EVIDENCE_BROKER))
      @data_service_directory = data_service_directory ||
                                DataServiceDirectoryClient.new(query: french_query(CommonServicesInstance::DATA_SERVICE_DIRECTORY))
    end

    def read
      procedures = declared_procedures
      answers = swept(procedures).filter_map { |requirement| combinations(requirement) }
      lists = merged_lists(answers)
      types = combined_types(answers, lists)

      Declaration.new(
        reference_frameworks: merged_frameworks(procedures.flat_map(&:reference_frameworks)),
        requirements: requirements(procedures, answers, lists),
        evidence_type_lists: lists, evidence_types: types,
        **providing(types.flat_map { |type| data_services(type.key) }),
      )
    end

    # One requirement of the catalogue as the Evidence Broker publishes it,
    # whether France declares anything for it or not. It is the requirement a
    # new combination points to (`R-LCM-SUB-S073`); `nil` when the catalogue
    # holds no such requirement.
    def requirement(identifier)
      asking(:evidence_broker, 'requirement-id': identifier) do
        @evidence_broker.requirement_evidence(requirement_id: identifier, country_code: nil, parser: Declaration::CatalogueRequirementParser)
          .requirement
      end
    end

    # What France publishes for one requirement: its combinations, `NoMatch`
    # included, and the evidence types they carry.
    def declared_for(requirement_id) = combinations(requirement_id)

    # The data services publishing one French evidence type.
    def services_of(classification) = data_services(classification).map(&:data_service)

    private

    def french_query(service) = CommonServicesQuery.new(service, instance: CommonServicesInstance.new(service, country: COUNTRY), fresh: @fresh)

    # The catalogue, and whatever requirement a French procedure declares that
    # the catalogue would leave out: each its own question.
    def swept(procedures) = (catalogue + procedures.map { |found| found.requirement.key }).uniq

    def catalogue
      asking(:evidence_broker, {}) { @evidence_broker.requirements(parser: Declaration::CatalogueParser) } || []
    end

    def declared_procedures
      asking(:evidence_broker, 'country-code': COUNTRY) do
        @evidence_broker.requirements(country_code: COUNTRY, parser: Declaration::RequirementsParser)
      end || []
    end

    def combinations(requirement_id)
      asking(:evidence_broker, 'requirement-id': requirement_id, 'country-code': COUNTRY) do
        answer = @evidence_broker.requirement_evidence(requirement_id:, country_code: COUNTRY, parser: Declaration::EvidenceTypesParser)
        reject_unasked_requirement(answer.requirement, requirement_id)
        answer
      end
    end

    def data_services(classification)
      asking(:data_service_directory, 'evidence-type-classification': classification, 'country-code': COUNTRY) do
        readings = @data_service_directory.data_services(evidence_type_classification: classification, country_code: COUNTRY,
          parser: Declaration::DataServicesParser)
        readings.each { |reading| reject_unasked_service(reading.data_service, classification) }
        readings
      end || []
    end

    def merged_lists(answers) = merged(answers.flat_map(&:evidence_type_lists))

    def combined_types(answers, lists)
      combined = lists.flat_map(&:evidence_types)

      merged(answers.flat_map(&:evidence_types).select { |type| type.key.in?(combined) })
    end

    def providing(readings)
      {
        data_services: merged(readings.map(&:data_service)),
        evidence_providers: merged(readings.map(&:evidence_provider)),
        access_services: merged(readings.map(&:access_service)),
      }
    end

    # Those a French procedure declares, and those a French combination meets.
    def requirements(procedures, answers, lists)
      combined = lists.map(&:requirement)

      merged([*procedures.map(&:requirement), *answers.map(&:requirement).select { |found| found.key.in?(combined) }])
    end

    # A procedure declaring several requirements comes back once under each.
    def merged_frameworks(frameworks)
      merged(frameworks, except: :requirements).map do |framework|
        framework.with(requirements: frameworks.select { |same| same.key == framework.key }.flat_map(&:requirements))
      end
    end

    # The same object comes back in several answers. Kept once when they agree;
    # refused when they do not, keeping either copy would lose the other.
    def merged(entries, except: [])
      entries.group_by(&:key).map do |key, same|
        next same.first if same.map { |entry| entry.to_h.except(*except) }.uniq.one?

        raise CommonServicesError, I18n.t('gateways.directories.french_declaration.inconsistent', key: Array(key).join(' '))
      end
    end

    def reject_unasked_requirement(requirement, asked)
      return if requirement.key == asked

      raise CommonServicesError, I18n.t('gateways.directories.french_declaration.unasked_requirement', answered: requirement.key, asked:)
    end

    def reject_unasked_service(service, classification)
      return if service.evidence_type == classification

      raise CommonServicesError,
        I18n.t('gateways.directories.french_declaration.unasked_service', service: service.key, evidence_type: service.evidence_type, asked: classification)
    end

    # The question is named by the parameters it was asked with, as the
    # directory received them.
    def asking(directory, parameters)
      yield
    rescue CommonServicesError => e
      return if e.nothing_published?

      raise CommonServicesError.new(
        I18n.t("gateways.directories.french_declaration.#{directory}", question: parameters.to_query.presence || '∅',
          error: e.message),
        code: e.code,
      )
    end
  end
end
