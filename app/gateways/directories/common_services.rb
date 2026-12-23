module Directories
  # Both services answer 200 with a named code, and only a handful of those
  # codes mean "the caller asked for something that does not exist" rather than
  # "the directory is unwell".
  class CommonServices
    UNKNOWN_PROCEDURE = %w[EB:ERR:0001 EB:ERR:0005 EB:ERR:0006].freeze
    NO_PROVIDER = %w[DSD:ERR:0001 DSD:ERR:0002].freeze

    # `EB:ERR:0001` — « The result set is empty » — is the directory holding no
    # information about this requirement in the country asked, and is the one a
    # caller may hold back. `EB:ERR:0002` — « The requirement requested,
    # represented by the requirement id, does not exist » (chapter 3.2.4
    # §4.4.4) — is never a fact about a country: on a requirement the first
    # query has just listed it says the directory contradicts itself, so it
    # stays loud however many other requirements publish.
    NO_EVIDENCE_INFORMATION = %w[EB:ERR:0001].freeze
    UNKNOWN_REQUIREMENT = %w[EB:ERR:0002].freeze

    # `requirement` is the one a request has to declare (R-EDM-REQ-S011).
    RequiredEvidence = Data.define(:requirement, :evidence_types) do
      # A country declaring `NoMatch` and a directory refusing the query both
      # land here as no types. Carrying the reason on each entry is OOTS-54.
      def published? = evidence_types.any?
    end

    def initialize(evidence_broker: nil, data_service_directory: nil)
      @evidence_broker = evidence_broker || EvidenceBrokerClient.new
      @data_service_directory = data_service_directory || DataServiceDirectoryClient.new
    end

    # A procedure is ours, so its requirements are read in our own jurisdiction,
    # where the evidence types that meet them are read in the country being
    # asked.
    #
    # Every requirement of the procedure, and not the first: they are
    # conjunctive — « Each procedure has one or more specific requirements that
    # need to be fulfilled by the User that executes the procedure » (chapter
    # 3.2.3) — so one dropped is a piece of evidence that will be missing. The
    # second query takes `requirement-id` as MANDATORY (chapter 3.2.4).
    #
    # A requirement the directory holds nothing for is kept, empty: it is still
    # one the procedure rests on, and the count of them is what chapter 4.4
    # multiplies the conversation timeout by. Its refusal becomes the answer
    # only if no requirement published anything — the country is asked about
    # each requirement separately, so its silence about one is no verdict on the
    # others.
    def required_evidence_for_procedure(procedure_code, country_code)
      deferred = nil
      found = procedure_requirements(procedure_code)

      resolved = refusing(UNKNOWN_REQUIREMENT, procedure_code, country_code) do
        found.map do |requirement|
          types = types_satisfying(requirement, procedure_code, country_code) { |held| deferred ||= held }

          RequiredEvidence.new(requirement:, evidence_types: types)
        end
      end

      raise deferred if deferred && resolved.none?(&:published?)

      resolved
    end

    # Every requirement is validated, not merely the one an exchange ends up
    # carrying: an identifier R-EDM-REQ-C008 refuses says the same thing about
    # the directory wherever it sits in the answer, and passing over it would
    # hide that until a correspondent rejected the message.
    def procedure_requirements(procedure_code)
      found = translating(UNKNOWN_PROCEDURE, ProcedureCodeNotFound,
        'gateways.directories.common_services.unknown_procedure', procedure: procedure_code) do
        @evidence_broker.requirements(
          procedure_code:, country_code: ::Declaration::COUNTRY,
        )
      end

      raise ProcedureCodeNotFound, "#{unknown_procedure(procedure_code)}." if found.empty?

      found.map { |requirement| vetted(requirement, :announced_requirement) }
    end

    # Grouped as the directory groups them: the user chooses one list, every
    # type of which is required (chapter 3.2.2 §2.3).
    def evidence_type_lists(requirement_id, country_code)
      unknown_requirement_refusing(requirement_id) do
        @evidence_broker.evidence_type_lists(requirement_id:, country_code:)
      end
    rescue CommonServicesError => e
      raise unless NO_EVIDENCE_INFORMATION.include?(e.code)

      []
    end

    # A requirement the caller already knows, asked for by the second query
    # alone: chapter 3.2.4 §4.3 has it based « on a requirement that is known to
    # the Procedure Portal or that is determined via the Evidence Broker's first
    # query », and chapter 1 §6.2 leaves the broker out altogether « in
    # situations where the evidence requester already has obtained the response
    # information ». No procedure is asked about, so none has to declare it.
    def required_evidence_for_requirement(requirement_id, country_code)
      answer = requirement_refusing(requirement_id, country_code) do
        @evidence_broker.requirement_evidence(requirement_id:, country_code:)
      end

      RequiredEvidence.new(requirement: vetted(answer.requirement, :announced_requirement),
        evidence_types: answer.evidence_types)
    end

    def requirement(requirement_id)
      answer = unknown_requirement_refusing(requirement_id) do
        @evidence_broker.requirement_evidence(requirement_id:, country_code: nil)
      end

      vetted(answer.requirement, :announced_requirement)
    end

    # One service and not the providers it publishes: chapter 4.5.1 has a
    # request adopt this record into its `DataServiceEvidenceType`, identifier
    # and distribution included — things a provider on its own does not carry.
    #
    # The first that names a provider, rather than simply the first: a record
    # published without `sdg:AccessService` breaks R-DSD-RESP-S014, and writing
    # its identifier would pair it with a provider another record announced.
    def data_service(evidence_type_id, country_code, classifications: {})
      published = translating(NO_PROVIDER, CountryCodeNotFound,
        'gateways.directories.common_services.no_provider',
        evidence_type: evidence_type_id, country: country_code) do
        asking_classification(evidence_type_id, country_code) do
          @data_service_directory.data_services(
            evidence_type_classification: evidence_type_id, country_code:, classifications:,
          )
        end
      end

      vetted(published.find { |service| service.providers.any? }, :announced_data_service)
    end

    private

    def asking_classification(evidence_type_id, country_code)
      yield
    rescue CommonServicesError => e
      raise unless e.code == ProviderClassificationRequired::CODE

      raise ProviderClassificationRequired.new(
        "#{I18n.t('gateways.directories.common_services.provider_classification_required',
          evidence_type: evidence_type_id, country: country_code)} : #{e.message}.",
        classifications: e.classifications,
      )
    end

    # Vetted here rather than when the directory was read: what this façade
    # hands back goes into a message, where the console lists what a directory
    # publishes as it publishes it.
    def vetted(published, subject) = published&.validate!(subject, error: InvalidDirectoryEntry)

    def types_satisfying(requirement, procedure_code, country_code)
      refusing(NO_EVIDENCE_INFORMATION, procedure_code, country_code) do
        @evidence_broker.evidence_types(requirement_id: requirement.id, country_code:)
      end
    rescue EvidenceTypeNotFound => e
      yield e
      []
    end

    def refusing(codes, procedure_code, country_code, &)
      translating(codes, EvidenceTypeNotFound,
        'gateways.directories.common_services.no_evidence_type',
        procedure: procedure_code, country: country_code, &)
    end

    def requirement_refusing(requirement_id, country_code, &)
      unknown_requirement_refusing(requirement_id) do
        translating(NO_EVIDENCE_INFORMATION, EvidenceTypeNotFound,
          'gateways.directories.common_services.no_evidence_for_requirement',
          requirement: requirement_id, country: country_code, &)
      end
    end

    def unknown_requirement_refusing(requirement_id, &)
      translating(UNKNOWN_REQUIREMENT, RequirementNotFound,
        'gateways.directories.common_services.unknown_requirement', requirement: requirement_id, &)
    end

    def unknown_procedure(code)
      I18n.t('gateways.directories.common_services.unknown_procedure', procedure: code)
    end

    def translating(codes, error, key, **interpolations)
      yield
    rescue CommonServicesError => e
      raise unless codes.include?(e.code)

      raise error, "#{I18n.t(key, **interpolations)} : #{e.message}."
    end
  end
end
