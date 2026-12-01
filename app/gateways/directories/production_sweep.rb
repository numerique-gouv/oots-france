module Directories
  # Everything the public page of available evidence shows, asked of the
  # production directories: the catalogue, the evidence type lists of each
  # requirement, and the Data Service Directory for each evidence type in the
  # country publishing it — chapter 3.1.4 §4.2.2 makes both parameters
  # mandatory, so one query per pair.
  #
  # Every query goes to the production instance its `country-code` designates
  # (chapter 3.4 §3), and a member state running its own is read there and only
  # there (§2), as `Federation` reads the console's.
  #
  # Raises on anything the page could not state of the deployment's instance:
  # an outage, an unreadable or unsigned answer, a refusal other than the three
  # below and the `EB:ERR:0001` `Catalogue` keeps — the copy is then left as it
  # was. A member state whose own instance, or whose record, cannot be read is
  # set aside instead, with what made it fail.
  class ProductionSweep
    # « No data service », « unknown evidence type », « the user must say more »
    # (chapter 3.1.4 §4.4.2): what the page states on the line of a country.
    STATED_REFUSALS = %w[DSD:ERR:0001 DSD:ERR:0002 DSD:ERR:0005].freeze

    PRODUCTION = CommonServicesInstance::PRODUCTION

    UNREADABLE_RECORD = [
      CommonServicesInstance::NoRecord, CommonServicesInstance::DnsFailure, CommonServicesInstance::RefusedRecord
    ].freeze

    # `own_instances` are the countries not read from the deployment's
    # instance — those running their own, and those whose record could not
    # be read —, `absences` `{ 'IT' => CommonServicesError }` those the copy
    # is taken without.
    Result = Data.define(:answers, :own_instances, :absences)

    def initialize(connection: nil, country_codes: -> { CodeListClient.new.country_names.keys })
      @connection = connection
      @country_codes = country_codes
    end

    def call
      ensure_resolver_answers
      recorder = AnswerRecorder.new
      evidence_broker = EvidenceBrokerClient.new(query: query(CommonServicesInstance::EVIDENCE_BROKER, recorder))
      home = Catalogue.new(evidence_broker:)
      own = own_instances(home)
      federation = Federation.new(evidence_broker:, home:, own_instances: own)
      unreadable = unreadable_data_service_directories(federation, recorder)
      absences = federation.failures.merge(unreadable)

      Result.new(answers: recorder.answers, own_instances: own.codes, absences: absences.sort.to_h)
    end

    private

    # The deployment's record, past the cache: a resolver that answers
    # nothing would otherwise leave every other country unreadable, and the
    # copy would be taken without all of them.
    def ensure_resolver_answers = CommonServicesInstance.new(CommonServicesInstance::EVIDENCE_BROKER, environment: PRODUCTION).resolve

    def own_instances(home)
      OwnInstances.new(country_codes: -> { @country_codes.call.presence || raise(unreadable_code_list) },
        environment: PRODUCTION, declared: -> { home.countries })
    end

    # Without the code list, a country that runs its own instance and that
    # the deployment's instance declares nothing on would not even be tried,
    # and the copy would leave it out without a word: the copy fails instead,
    # and the previous one stays.
    def unreadable_code_list = CommonServicesError.new(I18n.t('gateways.directories.production_sweep.no_country_codes'))

    # The pairs are read first: an instance failing on the way is set aside
    # from them all, and `failures` names it once every list was.
    def unreadable_data_service_directories(federation, recorder)
      pairs = evidence_pairs(federation)
      data_service_directory = DataServiceDirectoryClient.new(query: query(CommonServicesInstance::DATA_SERVICE_DIRECTORY, recorder))

      ask_all(data_service_directory, pairs, federation.failures)
    end

    # Not for the smoke-test requirements, which the page never shows: chapter
    # 3.7 §4, « Clients should limit unnecessary access ».
    def evidence_pairs(federation)
      lists = federation.requirements.reject(&:smoke_test?).flat_map { |requirement| federation.evidence_type_lists(requirement) }

      lists.select { |list| list.country.present? }
        .flat_map { |list| list.evidence_types.map { |type| [type.id, list.country] } }.uniq
    end

    def ask_all(data_service_directory, pairs, failures)
      pairs.each_with_object({}) do |(type, country), absences|
        next if failures.key?(country) || absences.key?(country)

        error = ask(data_service_directory, type, country)
        absences[country] = error if error
      end
    end

    # The country's own instance, or its record, failing sets it aside; the
    # deployment's instance failing fails the copy, whatever country the query
    # names.
    def ask(data_service_directory, type, country)
      data_service_directory.data_services(evidence_type_classification: type, country_code: country)
      nil
    rescue CommonServicesError => e
      return if e.code.in?(STATED_REFUSALS)
      raise if deployment?(country, e)

      e
    rescue Resolv::ResolvTimeout => e
      raise if home?(country)

      data_service_directory_of(country).timed_out(e)
    end

    def deployment?(country, error)
      return true if home?(country)
      return false if UNREADABLE_RECORD.any? { |kind| error.is_a?(kind) }

      data_service_directory_of(country).base_url == data_service_directory_of(nil).base_url
    end

    def home?(country) = country.casecmp?(Settings.common_services_country_code)

    def data_service_directory_of(country)
      CommonServicesInstance.new(CommonServicesInstance::DATA_SERVICE_DIRECTORY, environment: PRODUCTION, country:)
    end

    def query(service, recorder)
      CommonServicesQuery.new(service, environment: PRODUCTION, connection: @connection, fresh: true, recorder:)
    end
  end
end
