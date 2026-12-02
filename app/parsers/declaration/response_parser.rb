class Declaration
  # What the readings of France's declaration share: they read what a
  # directory publishes as it is, without the validation an exchange applies,
  # and refuse what the base cannot hold rather than drop it — a submission
  # leaving it out would remove it from the directories (chapter 3.6.3 §3.1).
  class ResponseParser < CommonServicesResponseParser
    # What the base holds of each element it reads: the children, then those
    # it holds several of. Anything else — an element, a second one, an
    # attribute — would be lost, and is refused. One exception: a title under
    # `RelatedTo` is read past, R-LCM-SUB-S040 forbidding it in a submission.
    HELD = {
      'Requirement' => [%w[Identifier Name Description ReferenceFramework EvidenceTypeList], %w[Name Description ReferenceFramework EvidenceTypeList]],
      'ReferenceFramework' => [%w[Identifier Title Description RelatedTo Jurisdiction], %w[Title Description]],
      'RelatedTo' => [%w[Identifier Title], %w[Title]],
      'Jurisdiction' => [%w[AdminUnitLevel1], []],
      'EvidenceTypeList' => [%w[Identifier Name MatchType MatchDescription EvidenceType Jurisdiction], %w[Name MatchDescription EvidenceType]],
      'EvidenceType' => [%w[EvidenceTypeClassification Title Description StructuredEvidenceTypeDistribution],
                         %w[Title Description StructuredEvidenceTypeDistribution]],
      'StructuredEvidenceTypeDistribution' => [%w[Format ConformsTo], []],
      'DataServiceEvidenceType' => [%w[Identifier EvidenceTypeClassification Title Description DistributedAs AccessService
                                       AuthenticationLevelOfAssurance Note], %w[Title Description DistributedAs Note]],
      'DistributedAs' => [%w[Format Language ConformsTo], %w[Language]],
      'AccessService' => [%w[Identifier Name ConformsTo Publisher], %w[Name ConformsTo]],
      'Publisher' => [%w[Identifier Name Address Jurisdiction], %w[Name]],
      'Address' => [EvidenceProvider::ADDRESS_LINES, []],
    }.freeze

    # Held by language: two of one language, or one without, would be lost.
    WORDINGS = %w[Title Name Description Note MatchDescription].freeze

    # Whose identifier is held with its scheme.
    PARTIES = %w[AccessService Publisher].freeze

    private

    def reject_unheld(node, owner:, ignored: [])
      unheld = unheld_in(node, ignored)
      return if unheld.empty?

      raise CommonServicesError,
        I18n.t('parsers.declaration.response.unsupported', elements: unheld.uniq.map { |name| name.include?(':') ? name : "sdg:#{name}" }.join(', '), owner:)
    end

    def unheld_in(node, ignored)
      children, several = HELD.fetch(node.name, [[], []])
      found = read_children(node, ignored)

      [
        *unheld_children(found.map { |child| qualified_name(child) }, children, several),
        *ambiguous_wordings(found),
        *unheld_attributes(node),
        *found.select { |child| qualified_name(child).in?(children) }.flat_map { |child| unheld_in(child, []) },
      ]
    end

    def read_children(node, ignored) = node.element_children.reject { |child| qualified_name(child).in?(ignored) || foreign?(child) }

    def unheld_children(names, children, several)
      (names.uniq - children) + names.tally.select { |name, count| count > 1 && !name.in?(several) }.keys
    end

    def unheld_attributes(node)
      held = [*('lang' if node.name.in?(WORDINGS)), *('schemeID' if node.name == 'Identifier' && node.parent.name.in?(PARTIES))]

      node.attribute_nodes.map { |found| qualified_name(found) }.reject { |name| name.in?(held) }.map { |name| "#{node.name}/@#{name}" }
    end

    # The readers ask for `sdg:` elements and unqualified attributes: anything
    # else bearing a held name would pass for it unread.
    def qualified_name(node)
      held = node.element? ? node.namespace&.href == NAMESPACES.fetch('sdg') : node.namespace.nil?
      held ? node.name : "#{node.namespace&.prefix || node.namespace&.href}:#{node.name}"
    end

    def ambiguous_wordings(children)
      children.select { |child| child.name.in?(WORDINGS) }.group_by(&:name).filter_map do |name, wordings|
        name unless distinct_languages?(wordings.map { |wording| attribute(wording, 'lang') })
      end
    end

    def distinct_languages?(languages) = languages.none?(&:blank?) && languages.uniq.size == languages.size

    # What another country declares, which an answer may carry around what
    # France declares: not read, so not judged.
    def foreign?(node)
      return false unless node.name.in?(%w[ReferenceFramework EvidenceTypeList])

      countries = all(node, './sdg:Jurisdiction/sdg:AdminUnitLevel1').map { |found| found.text.strip }
      countries.one? && countries.first.match?(/\A[A-Z]{2}\z/) && countries.first != COUNTRY
    end

    def french(nodes) = nodes.reject { |node| foreign?(node) }

    # What names an object in the directories, without which the base can
    # neither hold it nor tell it from another.
    def required(value, element, owner:)
      return value if value.present?

      raise CommonServicesError, I18n.t('parsers.declaration.response.missing', element: "sdg:#{element}", owner:)
    end

    # Every registry object of the answer is read: one the reader skipped
    # would be removed by a submission.
    def records(path)
      found = super
      return found if found.size == registry_objects.size && registry_objects.all? { |object| single_record?(object) }

      raise CommonServicesError, I18n.t('parsers.declaration.response.unread', count: registry_objects.count { |object| !single_record?(object) || at(object, path).nil? })
    end

    def single_record?(object) = object.element_children.one? && all(object, './rim:Slot/rim:SlotValue/*').one?

    # Both Evidence Broker queries carry the requirement whole.
    def read_requirement(found)
      Requirement.new(
        identifier: required(text(found, './sdg:Identifier'), 'Identifier', owner: 'sdg:Requirement'),
        names: wordings(found, 'Name'),
        descriptions: wordings(found, 'Description'),
      )
    end

    # Read the same in every directory answer, whatever object it belongs to.
    def wordings(node, element) = by_language(all(node, "./sdg:#{element}"))

    def texts(node, element) = all(node, "./sdg:#{element}").map { |found| found.text.strip }

    # What is not another country's, by `foreign?`, must be France's.
    def country(node)
      found = text(node, './sdg:Jurisdiction/sdg:AdminUnitLevel1').presence
      return found if found.nil? || found == COUNTRY

      raise CommonServicesError, I18n.t('parsers.declaration.response.not_french', country: found, owner: "sdg:#{node.name}")
    end
  end
end
