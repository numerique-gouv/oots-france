module Directories
  # What every instance of the Evidence Broker publishes, read together.
  #
  # Chapter 3.4 §2 lets a member state keep its data in an instance of its own
  # rather than the Commission's, and makes the two options exclusive: « data
  # for a given Member State can […] be looked up either in the Commission
  # instance or in an instance provided by the Member State ». So each country
  # that runs one (`OwnInstances`) is read from it, with its `country-code` —
  # the requester's for the requirements, the provider's for the evidence types
  # (§3) —, and what the deployment's instance still holds on that country is
  # set aside, declarations and evidence type lists alike.
  #
  # Joining the instances on one page is the console's choice; the TDD neither
  # provide for it nor forbid it. A requirement is one entry per UUID, the last
  # segment the pages address it by, whatever host each instance writes its
  # identifier under: the deployment's instance gives its wording, and each
  # instance is asked about it with the identifiers it gave itself.
  #
  # An instance of a member state that gives no readable answer is named in
  # `failures`, and the page shows the others: what it failed to give is
  # missing, and it is counted among the providers of no requirement. The
  # requirements it gave before failing on a sweep stay listed.
  class Federation
    include CatalogueReading

    # `country_codes` are the countries tried for an instance of their own,
    # those of the code list, or those the deployment's instance declares when
    # the list cannot be read: an empty list would otherwise show what the
    # Commission still holds on a country, without a word.
    #
    # `own_instances` tells which countries run one in place of resolving their
    # records — what a copy of the directories kept of them —, and `home` is
    # the deployment's catalogue when the caller reads it too.
    def initialize(evidence_broker: nil, country_codes: -> { [] }, own_instances: nil, home: nil)
      @evidence_broker = evidence_broker || EvidenceBrokerClient.new
      @home = home || Catalogue.new(evidence_broker: @evidence_broker)
      @own = own_instances || OwnInstances.new(country_codes: -> { country_codes.call.presence || @home.countries })
      @own_catalogues = {}
      @failed = {}
    end

    def requirements
      @requirements ||= joined([home_requirements, *own_catalogues.map { |code, catalogue| read(code, catalogue) }])
    end

    def requirement(uuid) = or_failure(super)

    # The combination publishing one evidence type, among those the
    # requirement's page shows.
    def publishing_list(uuid, evidence_type_uuid)
      or_failure(lists(uuid).find { |list| list.evidence_types.any? { |type| type.uuid == evidence_type_uuid } })
    end

    # Who publishes for each requirement, once every instance was swept: an
    # instance failing on the way is set aside from them all, and not only from
    # the requirements read after it.
    def publishing(requirements)
      published = requirements.index_with { |requirement| publishing_countries(requirement) }
      failed = failures.keys
      published.transform_values { |codes| codes - failed }
    end

    # The lists a listing reads: those carrying evidence types.
    def evidence_type_lists(requirement) = all_lists(requirement.uuid).select(&:published?)

    # Every list of one requirement, `NoMatch` included. The deployment's
    # instance is asked as a page about one requirement always asked it, a
    # refusal reaching the page; an instance of a member state is asked as a
    # sweep is, and its refusal sets it aside.
    def lists(uuid) = home_lists(uuid, strict: true) + own_lists(uuid)

    # Every list of one requirement, `NoMatch` included, the countries whose
    # instance could not be read set aside; `nil` when the deployment's
    # instance refuses by `EB:ERR:0001` and no instance of a member state
    # publishes anything on it either.
    def lists_or_nothing(uuid)
      home = home_lists_or_nothing(uuid)
      own = own_lists(uuid)
      return if home.nil? && own.empty?

      failed = failures.keys
      (Array(home) + own).reject { |list| list.country.in?(failed) }
    end

    # What a page about one country reads: its own instance if it runs one, the
    # deployment's otherwise. Raises the error of its record when unreadable.
    def catalogue_of(code) = @own.own?(code) ? own_catalogue(code) : @home

    # The lists one country publishes for a requirement, read where that country
    # publishes. Its instance answering `EB:ERR:0001` for every identifier it
    # gave is shown as that refusal, as the deployment's instance's is; any other
    # refusal is raised at once.
    def lists_in(uuid, code)
      return home_lists(uuid, strict: true).select { |list| list.country == code } unless @own.own?(code)

      own_lists_in(uuid, code)
    end

    # The instances whose answers the page shows, the deployment's first.
    def catalogues = [@home, *read_catalogues.values]

    # Each instance holding a requirement, with the identifier it was asked
    # about it under.
    def asked_about(uuid, catalogues: self.catalogues)
      catalogues.flat_map do |catalogue|
        held(catalogue, uuid).map { |found| [catalogue, found.id] }
      end
    end

    # How many requirements a listing asked an instance about.
    def swept_count(catalogue)
      return catalogue.asked_count unless catalogue.equal?(@home)

      requirements.count { |joined| @home.requirement(joined.uuid) }
    end

    # `{ 'IT' => CommonServicesError }`: the instances of member states that gave
    # no readable answer, in the order of their codes.
    def failures
      requirements
      @own.unreadable.merge(@failed).sort.to_h
    end

    private

    # What was found or, when nothing was while an instance of a member state
    # could not be read, its error: what is missing may be in that one, and the
    # error says more than a 404.
    def or_failure(found)
      raise failures.values.first if found.nil? && failures.any?

      found
    end

    def own_catalogues = @own.readable.keys.index_with { |code| own_catalogue(code) }

    def own_catalogue(code) = @own_catalogues[code] ||= Catalogue.new(evidence_broker: @evidence_broker, country: code)

    def read_catalogues
      requirements
      own_catalogues.except(*@failed.keys)
    end

    def home_requirements
      excluded = @own.codes

      @home.requirements.filter_map do |requirement|
        kept = requirement.reference_frameworks.reject { |declared| declared.country.in?(excluded) }
        next requirement if kept.size == requirement.reference_frameworks.size

        requirement.with_declarations(kept) if kept.any?
      end
    end

    def read(code, catalogue)
      catalogue.requirements
    rescue CommonServicesError => e
      @failed[code] = e
      []
    end

    def held(catalogue, uuid) = catalogue.requirements.select { |found| found.uuid == uuid }

    def joined(sources)
      sources.flatten.group_by(&:uuid).values.map do |same|
        same.one? ? same.first : same.first.with_declarations(same.flat_map(&:reference_frameworks))
      end
    end

    def all_lists(uuid) = home_lists(uuid) + own_lists(uuid)

    # The countries reading from an instance of their own are set aside.
    def home_lists(uuid, strict: false)
      found = @home.requirement(uuid)
      return [] unless found

      lists = strict ? @evidence_broker.evidence_type_lists(requirement_id: found.id) : @home.lists(found)
      lists.reject { |list| list.country.in?(@own.codes) }
    end

    def home_lists_or_nothing(uuid)
      home_lists(uuid, strict: true)
    rescue CommonServicesError => e
      raise unless e.code == Catalogue::EMPTY_RESULT_SET

      nil
    end

    def own_lists(uuid)
      read_catalogues.flat_map do |code, catalogue|
        held(catalogue, uuid).flat_map { |found| catalogue.lists(found) }
      rescue CommonServicesError => e
        @failed[code] = e
        []
      end
    end

    def own_lists_in(uuid, code)
      ids = held(own_catalogue(code), uuid).map(&:id)
      refusals, answers = ids.map { |id| asked_in(code, id) }.partition { |answer| answer.is_a?(CommonServicesError) }
      raise refusals.first if answers.empty? && refusals.any?

      answers.flatten
    end

    def asked_in(code, id)
      @evidence_broker.evidence_type_lists(requirement_id: id, country_code: code)
    rescue CommonServicesError => e
      raise unless e.code == Catalogue::EMPTY_RESULT_SET

      e
    end
  end
end
