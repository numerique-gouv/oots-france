class Declaration
  # One French evidence type added to a requirement or changed, applied to what
  # the directories publish for France: a submission replaces all of it
  # (chapter 3.6.3 §3.1), so the change travels inside everything else, as
  # read.
  #
  # The wording typed is written alike on the type and its data service:
  # chapter 3.2.5 §5.2.1 updates the `DataServiceEvidenceType` with the
  # `EvidenceType`, and §3.5 of 3.6.3 wants the two consistent. The formats are
  # distributions of the service alone: a type distributes only what has an
  # OOTS data model (`R-EB-SUB-C048`, `R-EB-SUB-C049`), which nothing here
  # types.
  class Revision
    # Two languages are typed; any other a directory publishes is resubmitted
    # as read.
    LANGUAGES = %w[EN FR].freeze

    class Refusal < StandardError
      attr_reader :key, :errors

      def initialize(key, errors = [])
        @key = key
        @errors = errors
        super(key.to_s)
      end
    end

    # What a directory publishes in the two languages typed, replaced by what was
    # typed, a blank one removing it; any other language kept as read.
    def self.worded(published, typed)
      LANGUAGES.reduce(published) do |wordings, language|
        typed[language].present? ? wordings.merge(language => typed[language]) : wordings.except(language)
      end
    end

    # `wording` is `{ titles:, descriptions:, formats:, level_of_assurance: }`,
    # the titles and descriptions by language, a blank one removing it; empty
    # for a type taken up as published.
    def initialize(wording:, uuid:, semantic_repository:)
      @titles, @descriptions, @formats, @level_of_assurance =
        wording.values_at(:titles, :descriptions, :formats, :level_of_assurance)
      @uuid = uuid
      @semantic_repository = semantic_repository
    end

    # The type `classification` names, given that wording. Its classification
    # identifies it (chapter 3.2.5 §5.2.1), and the identifier of its service
    # names that service in the directories: both stay.
    def change(declaration, classification)
      declaration.with(
        evidence_types: replaced(declaration.evidence_types, reworded(published_type(declaration, classification))),
        data_services: replaced(declaration.data_services, revised(sole_service(declaration, classification))),
        evidence_type_lists: declaration.evidence_type_lists.map { |list| renamed(list, classification) },
      )
    end

    # A new type meeting `requirement` alone, provided by the one provider and
    # the one access point France publishes: a combination of its own, beside
    # those France already publishes for it — two combinations are
    # alternatives (chapter 3.2.5 §5.4.2). `requirement` is the
    # `Declaration::Requirement` the Evidence Broker publishes: the combination
    # points to it, and `R-LCM-SUB-S073` wants it in the message.
    def add(declaration, requirement)
      refuse_no_match(declaration, requirement)
      provider, access_service = sole_parties(declaration)
      classification = "#{@semantic_repository}/evidencetypeclassifications/#{Declaration::COUNTRY}/#{@uuid.next}"

      declaration.with(
        evidence_types: [*declaration.evidence_types, new_type(classification)],
        data_services: [*declaration.data_services, new_service(classification, provider, access_service)],
        evidence_type_lists: [*declaration.evidence_type_lists, new_list(classification, { 'EN' => @titles['EN'] }, requirement)],
        requirements: with_requirement(declaration, requirement),
      )
    end

    # A type France already publishes, meeting `requirement` alone in a
    # combination of its own, beside those France already publishes for it.
    # The combination names the type without containing it (chapter 3.2.5
    # §5.2.2), and nothing in the chapter keeps two combinations from naming
    # the same type: only the combination is added, the type and its services
    # leave as read, once each. `name` is the one the form showed, for a
    # refusal to quote.
    def reuse(declaration, requirement, classification, name: nil)
      refuse_no_match(declaration, requirement)
      quoted = name.presence || classification
      type = published_type(declaration, classification, quoted:)
      refuse_already_alone(declaration, requirement, classification, quoted)

      declaration.with(
        evidence_type_lists: [*declaration.evidence_type_lists, reused_list(type, requirement)],
        requirements: with_requirement(declaration, requirement),
      )
    end

    private

    def published_type(declaration, classification, quoted: classification)
      type = declaration.evidence_types.find { |found| found.key == classification }
      raise Refusal.new(:evidence_type_unpublished, [quoted]) if type.nil?

      type
    end

    def sole_service(declaration, classification)
      services = declaration.data_services.select { |service| service.evidence_type == classification }
      return services.sole if services.one?

      raise Refusal.new(:evidence_type_services,
        [I18n.t('models.declaration.revision.services', classification:, count: services.size)])
    end

    # France saying it issues nothing for a requirement and an evidence type
    # meeting it cannot both be published; withdrawing `NoMatch` is not done
    # from here.
    def refuse_no_match(declaration, requirement)
      return unless declaration.evidence_type_lists.any? { |list| list.requirement == requirement.key && list.evidence_types.empty? }

      raise Refusal.new(:requirement_no_match, [requirement.key])
    end

    # The form does not offer a type already alone in a combination of the
    # requirement, but it reads the directories through the cache: read past
    # it, they may have published that alternative since.
    def refuse_already_alone(declaration, requirement, classification, quoted)
      return unless declaration.evidence_type_lists.any? { |list| list.requirement == requirement.key && list.evidence_types == [classification] }

      raise Refusal.new(:evidence_type_already_alone, [quoted])
    end

    # A submission names an access point only through a data service, so a new
    # service is bound to the one provider and the one access point France
    # publishes; with any other count the revision is refused.
    def sole_parties(declaration)
      providers = declaration.evidence_providers
      access_services = declaration.access_services
      return [providers.sole.key, access_services.sole.key] if providers.one? && access_services.one?

      raise Refusal.new(:french_parties,
        [I18n.t('models.declaration.revision.parties', providers: providers.size, access_services: access_services.size)])
    end

    def new_type(classification)
      EvidenceType.new(classification:, titles: worded({}, @titles), descriptions: worded({}, @descriptions), distributions: [])
    end

    def new_service(classification, provider, access_service)
      DataService.new(identifier: @uuid.next, evidence_type: classification, titles: worded({}, @titles),
        descriptions: worded({}, @descriptions), distributions: distributions([]), level_of_assurance: @level_of_assurance,
        notes: {}, evidence_provider: provider, access_service:)
    end

    def new_list(classification, names, requirement)
      EvidenceTypeList.new(identifier: @uuid.next, names:, match_type: nil, match_descriptions: {},
        country: Declaration::COUNTRY, requirement: requirement.key, evidence_types: [classification])
    end

    # Named after the type's English title, which `R-EB-SUB-C003` requires; a
    # type published without one keeps its first title, in its own language.
    def reused_list(type, requirement)
      new_list(type.key, type.titles.slice('EN').presence || type.titles.first(1).to_h, requirement)
    end

    def with_requirement(declaration, requirement)
      return declaration.requirements if declaration.requirements.any? { |found| found.key == requirement.key }

      [*declaration.requirements, requirement]
    end

    def reworded(type) = type.with(titles: worded(type.titles, @titles), descriptions: worded(type.descriptions, @descriptions))

    def revised(service)
      refuse_modelled_withdrawn(service)
      service.with(titles: worded(service.titles, @titles), descriptions: worded(service.descriptions, @descriptions),
        distributions: distributions(service.distributions), level_of_assurance: @level_of_assurance)
    end

    # Read past the cache, the service may publish a data model the form, filled
    # from the cache, did not know: nothing here types one, and chapter 3.2.5
    # §5.4.2 wants the format the type declares provided.
    def refuse_modelled_withdrawn(service)
      withdrawn = service.distributions.filter_map { |found| found['format'] if found['conforms_to'].present? }.uniq - @formats
      raise Refusal.new(:modelled_format_withdrawn, withdrawn) if withdrawn.any?
    end

    # France names a combination of one type after it.
    def renamed(list, classification)
      return list unless list.evidence_types == [classification]

      list.with(names: list.names.merge('EN' => @titles['EN']))
    end

    # In the order of `OotsMediaType::CODES`, each format as published when it
    # is — its languages and data model with it.
    def distributions(published)
      OotsMediaType::CODES.select { |format| format.in?(@formats) }.flat_map do |format|
        same = published.select { |distribution| distribution['format'] == format }
        same.presence || [{ 'format' => format, 'languages' => [], 'conforms_to' => nil }]
      end
    end

    def worded(published, typed) = self.class.worded(published, typed)

    def replaced(entries, entry) = entries.map { |found| found.key == entry.key ? entry : found }
  end
end
