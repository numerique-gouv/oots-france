module Directories
  # Chapter 3.4 §2 lets a member state keep its data in an instance of its own
  # rather than the Commission's, and makes the two options exclusive: « data
  # for a given Member State can […] be looked up either in the Commission
  # instance or in an instance provided by the Member State ». So each country
  # that runs one is read from it, with its `country-code` — the requester's for
  # the requirements, the provider's for the evidence types (§3) —, and what the
  # deployment's instance still holds on that country is set aside,
  # declarations and evidence type lists alike.
  #
  # Joining the instances on one page is the console's choice; the TDD neither
  # provide for it nor forbid it. A requirement is one entry per UUID, the last
  # segment the pages address it by, whatever host each instance writes its
  # identifier under: the deployment's instance gives its wording, and each
  # instance is asked about it with the identifiers it gave itself.
  class Federation
    include CatalogueReading

    # The countries the deployment's instance declares stand in for
    # `country_codes` when the code list cannot be read: an empty list would
    # otherwise show what the Commission still holds on a country, without a
    # word.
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

    def publishing_list(uuid, evidence_type_uuid)
      or_failure(lists(uuid).find { |list| list.evidence_types.any? { |type| type.uuid == evidence_type_uuid } })
    end

    def publishing(requirements)
      published = requirements.index_with { |requirement| publishing_countries(requirement) }
      failed = failures.keys
      published.transform_values { |codes| codes - failed }
    end

    def evidence_type_lists(requirement) = all_lists(requirement.uuid).select(&:published?)

    def lists(uuid) = home_lists(uuid, strict: true) + own_lists(uuid)

    def lists_or_nothing(uuid)
      home = home_lists_or_nothing(uuid)
      own = own_lists(uuid)
      return if home.nil? && own.empty?

      failed = failures.keys
      (Array(home) + own).reject { |list| list.country.in?(failed) }
    end

    def catalogue_of(code) = @own.own?(code) ? own_catalogue(code) : @home

    def lists_in(uuid, code)
      return home_lists(uuid, strict: true).select { |list| list.country == code } unless @own.own?(code)

      own_lists_in(uuid, code)
    end

    def catalogues = [@home, *read_catalogues.values]

    def asked_about(uuid, catalogues: self.catalogues)
      catalogues.flat_map do |catalogue|
        held(catalogue, uuid).map { |found| [catalogue, found.id] }
      end
    end

    def swept_count(catalogue)
      return catalogue.asked_count unless catalogue.equal?(@home)

      requirements.count { |joined| @home.requirement(joined.uuid) }
    end

    def failures
      requirements
      @own.unreadable.merge(@failed).sort.to_h
    end

    private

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
