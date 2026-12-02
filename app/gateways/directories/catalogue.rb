module Directories
  # What one instance of the Evidence Broker publishes.
  #
  # Every parameter of the requirements query is optional (chapter 3.2.4), and
  # asked with none it answers the whole catalogue of the instance the
  # deployment's country designates — in acceptance, 53 requirements carrying
  # 687 declarations across 27 countries. Asked with a `country-code`, it goes
  # to the instance that country designates (chapter 3.4 §3) and answers that
  # country's declarations. That answer is what the console lists, from three
  # angles: by procedure code, by requirement, and by country.
  #
  # It is read once and held for the request being served. `CommonServicesQuery`
  # caches the body rather than what was read from it, so asking twice costs a
  # second parse of some six hundred kilobytes.
  class Catalogue
    include CatalogueReading

    # The only refusal a sweep goes through: the Evidence Broker refuses by this
    # code when it holds no information on a requirement. A member state that
    # knows it satisfies none says so differently — an explicitly empty list in
    # a successful answer (chapter 3.2.4) — and that one reaches the pages.
    EMPTY_RESULT_SET = 'EB:ERR:0001'.freeze

    attr_reader :country

    def initialize(evidence_broker: nil, country: nil)
      @evidence_broker = evidence_broker || EvidenceBrokerClient.new
      @country = country
      @lists = {}
    end

    # An instance named by a country and holding nothing answers by
    # `EB:ERR:0001`: an empty catalogue, and not a refusal. The deployment's
    # instance refusing so is a page the reader must see, as ever.
    def requirements
      @requirements ||= @evidence_broker.requirements(**asked)
    rescue CommonServicesError => e
      raise unless country && e.code == EMPTY_RESULT_SET

      @requirements = []
    end

    # The lists that carry evidence types, every jurisdiction the query covers.
    def evidence_type_lists(requirement) = lists(requirement).select(&:published?)

    # What the instance holds on one requirement, swept requirement by
    # requirement and held for the request being served: the console asks it
    # two opposite questions — what a country publishes, and who publishes for a
    # requirement — and neither can be put to the directory for the catalogue at
    # once. Its query answers one requirement at a time, `requirement-id` being
    # the only mandatory parameter of chapter 3.2.4. Asked without a country, the
    # queries are the same for every page, which reads the same cached answers.
    #
    # Keyed by identifier and not by the requirement: `Requirement` carries no
    # value equality, so an object key would answer nothing for an instance
    # built anywhere else, exactly as `requirement(uuid)` and `procedure(code)`
    # address theirs by what names them.
    #
    # `NoMatch` lists are kept here and left out by `evidence_type_lists`. A
    # member state declaring it (chapter 3.2.4) states the very opposite of what
    # both questions ask, and counting it would put a requirement among those a
    # country satisfies — in a tally as much as in a listing. The declaration is
    # worth reading, on the page built around the requirement rather than around
    # the provider.
    def lists(requirement) = @lists[requirement.id] ||= swept(requirement)

    # Every requirement of the instance, each with what one country declares for
    # it — its `NoMatch` included, where `published_in` keeps only what it
    # publishes, and an empty list beside it, so that a requirement the country
    # has said nothing about is there to be read as such. One entry per UUID, as
    # in `published_in`.
    def declared_by(country_code)
      requirements.group_by(&:uuid).values.map do |same|
        declared = same.flat_map { |requirement| lists(requirement) }
          .select { |list| list.country == country_code && (list.published? || list.no_match?) }

        [same.first, declared]
      end
    end

    # How many requirements a sweep asks this instance about: one may be given
    # under several identifiers, each asked apart.
    def asked_count = requirements.map(&:id).uniq.size

    # Where the queries of this catalogue go, for the reader of the page.
    def address = CommonServicesInstance.new(CommonServicesInstance::EVIDENCE_BROKER, country:).base_url

    def interface = @evidence_broker.interface(country_code: country)

    def parameters = { 'country-code' => country }.compact

    private

    def asked = { country_code: country }.compact

    # A requirement nobody satisfies is a result of the sweep — `EB:ERR:0001`
    # is « the result set is empty » — and not a refusal of the page: the next
    # one may be satisfied. Any other refusal is raised, since swallowing it
    # would drop a requirement for a reason that is not "nobody publishes for
    # it", and raised naming the requirement it fell on: fifty-three questions
    # were asked, and the page would otherwise report the refusal of none in
    # particular.
    def swept(requirement)
      @evidence_broker.evidence_type_lists(requirement_id: requirement.id, **asked)
    rescue CommonServicesError => e
      return [] if e.code == EMPTY_RESULT_SET

      raise CommonServicesError.new(
        I18n.t('gateways.directories.catalogue.swept', requirement: requirement.uuid, error: e.message),
        code: e.code,
      )
    end
  end
end
