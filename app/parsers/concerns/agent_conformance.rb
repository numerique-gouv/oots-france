# Chapter 4.6 over an `sdg:Agent` of a received request. None of these rules
# narrows its context to a classification — `R-EDM-REQ-C073`, which does, is
# not here — so one reading serves the agent classified `ER`, the ones beside
# it, and the provider the request designates.
module AgentConformance
  include OotsNamespaces

  # `R-EDM-REQ-C012` measures 256 characters on the identifier itself — its
  # assertion reads `string-length(.)`, the context being `sdg:Identifier` —
  # where its prose names the `schemeID`. Held to the assertion: applied to the
  # scheme the clause would be dead, a long scheme already failing the exact
  # comparison to a code of the list.
  MAXIMUM_IDENTIFIER_LENGTH = 256

  # Chapter 4.5.1 §3.2 makes `sdg:Name` `1..n`, and `AgentType` carries
  # `minOccurs="1"`. No Schematron rule asserts that absence, so the detail
  # names the chapter.
  AGENT_NAME_REQUIRED = 'TDD 4.5.1 §3.2: EvidenceRequester agent name required'.freeze

  # No assertion over an absent identifier either: the context of
  # `R-EDM-REQ-C011` is `sdg:Identifier` itself, where `AgentType` declares it
  # without `minOccurs` and therefore requires it.
  AGENT_IDENTIFIER_REQUIRED = 'TDD 4.5.1 §3.2: EvidenceRequester agent identifier required'.freeze

  # The same two silences over the provider: §3.3 — « Evidence Provider slot
  # and example » — makes `Agent` `1..1`, `Identifier` `1..1` and `Name`
  # `1..n`, and `AgentType` carries the last two.
  PROVIDER_NAME_REQUIRED = 'TDD 4.5.1 §3.3: EvidenceProvider agent name required'.freeze

  PROVIDER_IDENTIFIER_REQUIRED = 'TDD 4.5.1 §3.3: EvidenceProvider agent identifier required'.freeze

  # What `R-EDM-REQ-S043` admits under the agent of the `EvidenceProvider` slot.
  PROVIDER_CHILDREN = %w[Identifier Name].freeze

  # What `R-EDM-REQ-S040` admits under each agent of the `EvidenceRequester`
  # collection.
  REQUESTER_CHILDREN = %w[Identifier Name Address Classification].freeze

  # The slot fixes the identifier each rule is published under, never the
  # classification: `C011`, `C012`, `C109` and `C108` judge every agent of the
  # `EvidenceRequester` collection, and `C017`, `C018`, `C111` and `C110` are
  # those four assertions again over the provider's slot.
  REQUESTER_COLLECTION_RULES = {
    identifier: 'R-EDM-REQ-C012', language: 'R-EDM-REQ-C109', language_code: 'R-EDM-REQ-C108',
    identifier_required: AGENT_IDENTIFIER_REQUIRED, scheme: 'R-EDM-REQ-C011',
    name_required: AGENT_NAME_REQUIRED,
  }.freeze

  RULES = {
    agent: REQUESTER_COLLECTION_RULES,
    platform: REQUESTER_COLLECTION_RULES,
    provider: {
      identifier: 'R-EDM-REQ-C018', language: 'R-EDM-REQ-C111', language_code: 'R-EDM-REQ-C110',
      identifier_required: PROVIDER_IDENTIFIER_REQUIRED, scheme: 'R-EDM-REQ-C017',
      name_required: PROVIDER_NAME_REQUIRED,
    }.freeze,
    # The agents of the slot the request does not designate. No context of
    # the provider's rules carries a positional predicate, so they break them
    # alike, but a refusal calling one « le fournisseur désigné » would name
    # the wrong one.
    accompanying_provider: {
      identifier: 'R-EDM-REQ-C018', language: 'R-EDM-REQ-C111', language_code: 'R-EDM-REQ-C110',
      scheme: 'R-EDM-REQ-C017',
    }.freeze,
    requirement_name: { language: 'R-EDM-REQ-C010', language_code: 'R-EDM-REQ-C009' }.freeze,
    requirement_description: { language: 'R-EDM-REQ-C094', language_code: 'R-EDM-REQ-C093' }.freeze,
    classification_description: { language: 'R-EDM-REQ-C022', language_code: 'R-EDM-REQ-C021' }.freeze,
    evidence_type_title: { language: 'R-EDM-REQ-C029', language_code: 'R-EDM-REQ-C028' }.freeze,
    # `C031`/`C030` are FATAL on the description although nothing copies it
    # into the answer.
    evidence_type_description: { language: 'R-EDM-REQ-C031', language_code: 'R-EDM-REQ-C030' }.freeze,
  }.freeze

  private

  # `R-EDM-REQ-C012`, `C018` on the provider, is one assertion holding two
  # things: the scheme is a known one, and the identifier stays under 256
  # characters. Both refusals name the rule; the wording says which half broke.
  def require_known_agent_scheme(scheme, id, wording)
    rule = RULES.fetch(wording).fetch(:identifier)
    refuse(rule, "parsers.evidence_request.#{wording}_scheme_unknown", scheme:) unless IdentifierScheme.agent_scheme?(scheme)
    return if id.length < MAXIMUM_IDENTIFIER_LENGTH

    refuse(rule, "parsers.evidence_request.#{wording}_id_too_long",
      length: id.length, maximum: MAXIMUM_IDENTIFIER_LENGTH)
  end

  # `R-EDM-REQ-C092` measures `normalize-space(.)` and asks for more than one
  # character, which is why the value is squished rather than merely stripped:
  # ` A ` is one character to the rule.
  def agent_name(name, wording)
    return name.text if name.text.squish.length > 1

    refuse('R-EDM-REQ-C092', "parsers.evidence_request.#{wording}_name_too_short", name: name.text)
  end

  # `R-EDM-REQ-C109`, `C111` on the provider, asserts `not(normalize-space(@lang)='')`,
  # so an attribute absent and one written blank break it alike. `R-EDM-REQ-C108`,
  # `C110` on the provider, then compares the raw value to the code list,
  # `.=$code` carrying no `i` flag and the list publishing upper case:
  # `lang="fr"` breaks it where `lang="FR"` does not, and so does ` FR `, which
  # the first rule accepts.
  def require_language(node, wording)
    rules = RULES.fetch(wording)
    language = attribute(node, 'lang')
    refuse(rules.fetch(:language), "parsers.evidence_request.#{wording}_without_language") if language.to_s.squish.empty?
    return language if LanguageCode.valid?(language)

    refuse(rules.fetch(:language_code), "parsers.evidence_request.#{wording}_language_unknown", language:)
  end

  # No rule fixes this order: an agent that reaches the checks below has passed
  # `C014`, so it is an intermediary platform, and its refusals may say so.
  def require_conformant_agent(agent)
    require_agent_classification(agent)
    require_agent_identifier(agent, :platform)
    require_agent_names(agent, :platform)
    require_agent_country(agent)
    require_agent_territory(agent, :platform)
  end

  # `R-EDM-REQ-S040` and `R-EDM-REQ-C016` name no classification, so they hold
  # the requester too, whose identifier and names
  # `EvidenceRequestParser#build_requester` judges. Agents are told apart raw:
  # ` ER ` satisfies `C013`, which normalises, and breaks `C014`, which does
  # not — as the Schematron does.
  def require_conformant_collection(agents)
    agents.each do |agent|
      refuse_unexpected_children(agent, REQUESTER_CHILDREN, 'R-EDM-REQ-S040',
        'parsers.evidence_request.collection_agent_unexpected_children')

      if text_at(agent, './sdg:Classification') == EvidenceRequester::REQUESTER
        require_agent_territory(agent, :agent)
      else
        require_conformant_agent(agent)
      end
    end
  end

  # `R-EDM-REQ-C013` normalises before asking that the classification not be
  # empty, so an absent element and a blank one break it alike. `C014` then
  # compares the raw value to `EvidenceRequester::CLASSIFICATIONS`, its `satisfies`
  # carrying no `i` flag and its context being the element, which is why it says
  # nothing of an agent that has none.
  def require_agent_classification(agent)
    classification = text_at(agent, './sdg:Classification')
    refuse('R-EDM-REQ-C013', 'parsers.evidence_request.platform_without_classification') if classification.to_s.squish.empty?
    return if EvidenceRequester::CLASSIFICATIONS.include?(classification)

    refuse('R-EDM-REQ-C014', 'parsers.evidence_request.platform_classification_unexpected', classification:)
  end

  # `R-EDM-REQ-C011`, `C017` over the provider's slot, asserts the attribute's
  # presence and nothing more, so one written empty satisfies it and falls to
  # `C012` — `C018` — which compares the value: the shape `C041` and `C042` take
  # on the beneficiary's identifier.
  def require_agent_identifier(agent, wording)
    identifier = at(agent, './sdg:Identifier')
    refuse(RULES.fetch(wording).fetch(:identifier_required), "parsers.evidence_request.#{wording}_without_identifier") if identifier.nil?

    require_identifier_scheme(identifier, wording)

    identifier
  end

  # Owed by any identifier present: no assertion requires one of an agent the
  # request does not designate.
  def require_identifier_scheme(identifier, wording)
    scheme = attribute(identifier, 'schemeID')
    refuse(RULES.fetch(wording).fetch(:scheme), "parsers.evidence_request.#{wording}_without_scheme") if scheme.nil?

    require_known_agent_scheme(scheme, identifier.text, wording)
  end

  # Every `sdg:Name` the agent carries, and not the first alone: `AgentType`
  # makes them `1..n`, and the contexts of `C092`, `C109`/`C111` and
  # `C108`/`C110` are the name element and its attribute, so each name is judged
  # on its own. An agent carrying none breaks no assertion, all three contexts
  # being the element or below, which is why that refusal names the chapter.
  def agent_names(agent, wording)
    names = all(agent, './sdg:Name')
    refuse(RULES.fetch(wording).fetch(:name_required), "parsers.evidence_request.#{wording}_without_name") if names.empty?

    names
  end

  def require_agent_names(agent, wording)
    agent_names(agent, wording).each do |name|
      agent_name(name, wording)
      require_language(name, wording)
    end
  end

  # `R-EDM-REQ-C015` alone, and no address required: `C073` is what demands one,
  # and it narrows itself to the agent classified `ER`. Every `sdg:AdminUnitLevel1`
  # is judged — that element is the rule's context — and compared exactly, its
  # assertion being an `=` with no `i` flag.
  def require_agent_country(agent)
    all(agent, './sdg:Address/sdg:AdminUnitLevel1').each do |declared|
      country = declared.text
      next if CountryIdentificationCode.valid?(country)

      refuse('R-EDM-REQ-C015', 'parsers.evidence_request.platform_country_unknown', country:)
    end
  end

  # `R-EDM-REQ-C016` holds every `sdg:AdminUnitLevel2` to the `NUTS` list and
  # requires none, its context being the element itself. Compared raw, the
  # assertion carrying neither `i` flag nor `normalize-space`: `FR101` satisfies
  # it and `fr101` does not. Its context is the `EvidenceRequester` collection
  # alone, so the provider's slot is not held to it.
  def require_agent_territory(agent, wording)
    all(agent, './sdg:Address/sdg:AdminUnitLevel2').each do |declared|
      territory = declared.text
      next if NutsCode.valid?(territory)

      refuse('R-EDM-REQ-C016', "parsers.evidence_request.#{wording}_territory_unknown", territory:)
    end
  end

  # No classification, chapter 4.5.1 §3.3 asking for none, and no address,
  # which `R-EDM-REQ-C073` requires of the agent classified `ER` alone.
  #
  # `R-EDM-REQ-S043` (`count(sdg:Identifier) + count(sdg:Name) = count(child::*)`),
  # `C017`, `C018`, `C110` and `C111` reach every agent of the slot value, their
  # contexts carrying no positional predicate. What §3.3 requires to be there,
  # an identifier and a name, is required of the designated agent, the first:
  # no assertion says anything of a second one's absences.
  def require_conformant_provider(agents)
    designated, *accompanying = agents
    require_agent_identifier(designated, :provider)
    require_agent_names(designated, :provider)
    accompanying.each { |declared| require_accompanying_provider(declared) }

    agents.each do |declared|
      refuse_unexpected_children(declared, PROVIDER_CHILDREN, 'R-EDM-REQ-S043',
        'parsers.evidence_request.provider_unexpected_children')
    end
  end

  # Neither an assertion nor chapter 4.5.1 §3.3 requires anything of an agent
  # the slot does not designate, so only what it carries is judged.
  #
  # `R-EDM-REQ-C092` is not applied here: `WordingConformance` reaches every
  # `sdg:Name` under that identifier, and applying it from here would refuse
  # under the designated provider's sentence, which names the wrong agent.
  def require_accompanying_provider(agent)
    all(agent, './sdg:Identifier').each { |identifier| require_identifier_scheme(identifier, :accompanying_provider) }
    all(agent, './sdg:Name').each { |name| require_language(name, :accompanying_provider) }
  end

  # Rules asserting `count(sdg:A) + count(sdg:B) = count(child::*)` leave the
  # count of each admitted element free and admit nothing of another namespace,
  # which the URI decides and never the prefix. `elements` counts what
  # `child::*` counts, comments and text nodes excluded.
  def refuse_unexpected_children(node, admitted, rule, key)
    unexpected = node.elements.reject { |child| child.namespace&.href == NAMESPACES.fetch('sdg') && admitted.include?(child.name) }
    return if unexpected.empty?

    refuse(rule, key, children: unexpected.map(&:name).uniq.join(', '))
  end
end
