# Everything it cannot read raises UnreadableMessageError, and so does
# everything `validate!` refuses — a request naming two evidence subjects is
# perfectly readable and still not one France may answer. Both become an
# `EDM:ERR:0003` response: a correspondent left without an answer learns
# nothing about what was wrong with what they sent.
class EvidenceRequestParser
  include SlotReading
  include QueryRequestReading
  include AgentConformance

  # The slots chapter 4.6 counts under `query:QueryRequest`, each under the rule
  # that counts it. `= 1` is what the readers below cannot say: they fetch the
  # slot they need and refuse its absence naming no rule, where a second copy of
  # it would go unseen.
  #
  # Two of the counted slots are not here, and the endpoint of their refusal is
  # why: `EvidenceRequest` is counted under `query:Query`, and
  # `EvidenceRequester` where the requester is read, `R-EDM-REQ-S012` being a
  # refusal no answer can carry — where everything counted here goes back in an
  # `EDM:ERR:0003`.
  REQUIRED_SLOTS = {
    'SpecificationIdentifier' => 'R-EDM-REQ-S005',
    'IssueDateTime' => 'R-EDM-REQ-S006',
    'Procedure' => 'R-EDM-REQ-S007',
    'PossibilityForPreview' => 'R-EDM-REQ-S009',
    'ExplicitRequestGiven' => 'R-EDM-REQ-S010',
    'EvidenceProvider' => 'R-EDM-REQ-S013',
    'Requirements' => 'R-EDM-REQ-S011',
  }.freeze

  # `R-EDM-REQ-S004`, copied from the Schematron rather than tightened: the rule
  # constrains neither the version nibble nor the variant one, so a reader that
  # asked for RFC 4122 in full would refuse identifiers the specification
  # accepts.
  IDENTIFIER = /\Aurn:uuid:\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/i

  # `R-EDM-REQ-C001` fixes a different literal on each line, so a reader holding
  # every request to one of them would refuse the correspondents of the other.
  attr_reader :specification

  delegate :possibility_for_preview?, :preview_location, :return_location, to: :preview

  def initialize(document, specification: EdmSpecification.preferred)
    @specification = specification
    @request = at(document, '/query:QueryRequest')
    RequestEnvelopeConformance.new(@request, specification:).require_query_request(at(document, '/*')) if @request.nil?
  end

  # Checked here and not by Schematron: chapter 4.6 assigns the duty of
  # validating to nobody and presents its Schematrons as a way to prove
  # instances correct.
  def validate!
    require_counted_slots
    judge(RequestEnvelopeConformance)
    require_one_evidence_subject
    require_requester_country
    require_conformant_agents
    judge(RequirementConformance)
    judge(ClassificationConformance)
    judge(EarlierLineConformance)
    judge(EchoedValueConformance)
    judge(RequestedEvidenceTypeConformance)
    judge(DescribedPersonConformance)
    require_conformant_document
    preview.validate!

    self
  end

  # Refused here, at the read, and not among the checks of `validate!`: some
  # callers read this attribute before validating or without validating at all,
  # and an identifier that breaks `R-EDM-REQ-S004` must reach none of them.
  #
  # What is at stake is the answer, not the request: `R-EDM-RESP-S004` and
  # `R-EDM-ERR-S004` hold `@requestId` to the same shape, so echoing back what
  # was received would have France sign a response that breaks a fatal rule.
  # An absent attribute is refused the same way, having nothing to echo at all.
  def request_id
    identifier = attribute(request, 'id').to_s.strip
    return identifier if identifier.match?(IDENTIFIER)

    refuse('R-EDM-REQ-S004', 'parsers.evidence_request.request_id_not_a_uuid',
      id: identifier.presence || I18n.t('parsers.evidence_request.unnamed_request_id'))
  end

  # `R-EDM-REQ-S022`: the slot holds a `rim:InternationalStringValueType` on the
  # 1.2 line, where the code sits in the `@value` of a `rim:LocalizedString` and
  # the `rim:Value` around it carries no text at all — 2.0.1 made the same slot
  # a plain `rim:StringValueType`. Read as the version writes it, or a
  # conformant 1.2 request is refused for a procedure it did name.
  def procedure_code
    return slot_text('Procedure', request) unless specification.translated_procedure?

    localised = at(slot('Procedure', request), './rim:SlotValue/rim:Value/rim:LocalizedString')

    require_content(attribute(localised, 'value'), 'parsers.slot_reading.empty', name: 'Procedure')
  end

  # `R-EDM-REQ-S016` lets the subject be a person or an organisation, and the
  # slot the request carries says which. A request carrying both is refused by
  # `validate!`; falling back on the other slot where one is malformed would
  # answer a message the rule refuses in a way no chapter names.
  def beneficiary
    find_slot('LegalPerson', query) ? legal_person : natural_person
  end

  # The requester is the one agent classified `ER`, `R-EDM-REQ-C074` counting
  # them. OOTS-France, or its foreign equivalent, travels in the same collection
  # classified `IP`, and answering the platform instead of the requester would
  # address the wrong party.
  def requester = build_requester(requester_agent)

  # Read without judging it: `requester` refuses an agent whose scheme, name or
  # language breaks a FATAL rule, and those refusals leave the correspondent no
  # answer, the journal being their only trace — see
  # `docs/journal_des_echanges.md`. The identifier and the country are usually
  # valid all the same, and an `AuditEvent` is no message a rule of the TDD
  # judges or anything echoes back.
  def declared_requester_id = declared { |agent| at(agent, './sdg:Identifier')&.text.presence }

  def declared_requester_country = declared { |agent| agent_country(agent) }

  # The agent the request designates, which every evidence response announces
  # as its `EP`: `R-EDM-REQ_EDM-RESP-15` and `-16` (FATAL) compare the
  # response's identifier and its scheme to the first `sdg:Identifier` of this
  # slot's first agent. Its names follow, the identifier under the names of the
  # configuration would describe two organisations in one agent.
  #
  # Keyed by language, which `R-EDM-REQ-S058` makes safe.
  def provider
    designated = provider_agents.first
    identifier = require_agent_identifier(designated, :provider)
    names = require_agent_names(designated, :provider)

    EvidenceProvider.new(
      identifier: EbmsIdentity.new(
        # Text, never a number, for the leading zero a SIRET may carry.
        id: require_content(identifier.text, 'parsers.evidence_request.provider_without_identifier'),
        type_id: attribute(identifier, 'schemeID'),
      ),
      descriptions: names.to_h { |name| [attribute(name, 'lang'), name.text] },
    )
  end

  # Keyed by language, which `R-EDM-REQ-S058` is what makes safe: it refuses two
  # sibling elements of one local name sharing a `lang`, so no two titles of an
  # accepted request can collide here — and the reading is called after
  # `validate!` by everything that answers.
  def evidence_type
    described = slot_content('EvidenceRequest', query, './sdg:DataServiceEvidenceType')
    titles = all(described, './sdg:Title').to_h { |title| [attribute(title, 'lang'), title.text] }

    EvidenceType.new(
      id: require_content(text_at(described, './sdg:EvidenceTypeClassification'),
        'parsers.evidence_request.evidence_type_without_id'),
      descriptions: titles,
      distribution_formats: requested_formats(described),
    )
  end

  private

  attr_reader :request

  def preview = @preview ||= PreviewConformance.new(request, specification:)

  # `R-EDM-REQ-S012` and `C074`, which `requester_agent` raises, leave no agent
  # whose identifier or country could be journalled as the requester's.
  def declared
    yield(requester_agent)
  rescue UnreadableMessageError
    nil
  end

  # `R-EDM-REQ-S012` counted here and not in `REQUIRED_SLOTS`: its refusal
  # carries no answer. Read through `require_slot` all the same, so that a
  # second `EvidenceRequester` slot is refused rather than ignored by
  # `slot_elements`, which takes the first.
  #
  # `R-EDM-REQ-S039` is refused here too, and carries no answer either: a
  # collection naming no agent leaves no value an exception could copy back.
  #
  # The assertion, and not its message: the test is `rim:Element/sdg:Agent` on
  # the `rim:SlotValue`, so **one** element carrying an agent satisfies it,
  # where the message reads « each rim:Element … MUST use the 'sdg:Agent' ». An
  # element carrying none beside one that does is therefore passed over.
  # Refused before `C074` counts the classifications: that count would
  # otherwise name a rule about agents that are not there.
  def agents
    @agents ||= begin
      require_slot('EvidenceRequester', 'R-EDM-REQ-S012')

      declared = slot_elements('EvidenceRequester', request).filter_map { |element| at(element, './sdg:Agent') }
      refuse('R-EDM-REQ-S039', 'parsers.evidence_request.collection_without_agent') if declared.empty?

      declared
    end
  end

  # `R-EDM-REQ-S042`: the slot value carries the agents themselves, an
  # `AnyValueType` where the `EvidenceRequester` slot is a collection of
  # `rim:Element`. All of them are handed over, the `1..1` of chapter 4.5.1 §3.3
  # being prose alone.
  #
  # Read only once `REQUIRED_SLOTS` has counted the slot: `slot` refuses an
  # absent one without naming a rule, and an `EDM:ERR:0003` whose `detail` is
  # empty tells neither the correspondent nor the journal what was broken.
  def provider_agents
    @provider_agents ||= begin
      declared = all(slot('EvidenceProvider', request), './rim:SlotValue/sdg:Agent')
      refuse('R-EDM-REQ-S042', 'parsers.evidence_request.provider_without_agent') if declared.empty?

      declared
    end
  end

  def requester_agent = @requester_agent ||= sole_agent_classified_requester

  # `R-EDM-REQ-C074` counts the agents classified `ER` and asks for exactly one.
  # Counted at the read of the requester and not among the checks of
  # `validate!`, so that a count that fails takes the reading down with it:
  # everything the journal knows of the requester passes through here, and a
  # check standing beside would let the first of two agents be recorded as
  # though it had been read.
  #
  # The comparison is raw, as the rule's is — `sdg:Classification='ER'`, where
  # `C073` normalises. An agent classified ` ER ` therefore counts for none
  # here, and is refused by `C014`, which compares raw too and does answer.
  def sole_agent_classified_requester
    classified = agents.select { |agent| text_at(agent, './sdg:Classification') == EvidenceRequester::REQUESTER }
    return classified.first if classified.one?

    refuse('R-EDM-REQ-C074', 'parsers.evidence_request.requester_agent_not_alone', count: classified.size)
  end

  # `= 1` and not `>= 1`: the rules count the slot, and two of the same name
  # leave which one is meant undecided. The scope is where the rule counts:
  # `R-EDM-REQ-S015` counts `EvidenceRequest` among the children of
  # `query:Query`, every other one among those of `query:QueryRequest`.
  def require_slot(name, rule, scope = request)
    return if all(scope, "./rim:Slot[@name='#{name}']").one?

    refuse(rule, 'parsers.evidence_request.slot_required', name:)
  end

  # Built at its rank and never before, so that the refusals keep the order of
  # `validate!`: the requester handed to `WordingConformance` must not raise its
  # `C074` before the envelope's refusals.
  def judge(family, **) = family.new(request, specification:, **).validate!

  def require_counted_slots
    REQUIRED_SLOTS.each { |name, rule| require_slot(name, rule) }
    require_slot('EvidenceRequest', 'R-EDM-REQ-S015', query)
  end

  def require_conformant_agents
    require_conformant_collection(agents)
    require_conformant_provider(provider_agents)
  end

  # R-EDM-REQ-S016: either a natural person or a legal one, and never both.
  def require_one_evidence_subject
    declared = all(query, "./rim:Slot[@name='NaturalPerson']").size +
               all(query, "./rim:Slot[@name='LegalPerson']").size
    return if declared == 1

    refuse('R-EDM-REQ-S016', 'parsers.evidence_request.evidence_subject_not_alone', count: declared)
  end

  # Refused among the checks of `validate!`, and not where the requester is
  # read: an error response carries no address for the agent it answers, so the
  # refusal becomes the `EDM:ERR:0003` a correspondent can learn from.
  #
  # `R-EDM-REQ-C073` counts the elements whose `normalize-space` is not empty
  # and asks for exactly one, so a second address or a blank one breaks it as
  # much as none at all. `R-EDM-REQ-C015` then judges the value that is there,
  # exactly and case included: its assertion is an `=`, with no `i` flag.
  def require_requester_country
    declared = all(requester_agent, './sdg:Address/sdg:AdminUnitLevel1').reject { |code| code.text.squish.empty? }
    refuse('R-EDM-REQ-C073', 'parsers.evidence_request.agent_without_country') unless declared.one?

    country = declared.first.text
    return if CountryIdentificationCode.valid?(country)

    refuse('R-EDM-REQ-C015', 'parsers.evidence_request.agent_country_unknown', country:)
  end

  # Every distribution the request names, and not the first alone: on the 2.0
  # line `R-EDM-REQ-C032` counts `sdg:DistributedAs` and asks for one « at
  # least », so a correspondent asking for a structured format with a
  # human-readable fallback beside it — the case chapter 4.5.1 §3.5 names — is
  # conformant.
  #
  # The 1.2.5 rule of that identifier counts the other way round, so the very
  # request the later line admits is refused there; `EarlierLineConformance`
  # holds both counts.
  #
  # Counted where the rule counts them, and the formats read from them: a
  # `sdg:DistributedAs` naming no format keeps `C032`, and refusing the request
  # under that identifier would name it a rule it did not break.
  #
  # Refused at the read and not among the checks of `validate!`: every caller
  # that reads an evidence type gets this count, which the reading of the
  # formats depends on.
  def requested_formats(described)
    distributions = all(described, './sdg:DistributedAs')
    EarlierLineConformance.new(request, specification:).require_counted_distributions(distributions)

    distributions.map { |distribution| text_at(distribution, './sdg:Format') }
  end

  # Run last of all, and no rule of the chapter fixes that order: it keeps to
  # the refusals of the readers above the identifier and the sentence of the
  # rule that names their subject, both more precise than what a walk can say. A
  # request carrying two evidence subjects, one of them a `rim:SlotValue`
  # declaring no type at all, is therefore refused under `R-EDM-REQ-S016` rather
  # than under `S034`.
  def require_conformant_document
    judge(RegRepShapeConformance)
    judge(WordingConformance, requester_agent:)
  end

  # Validated here rather than trusted: an incomplete person would otherwise
  # reach the templates, where `escape(nil)` renders an empty element — a
  # message that violates the specification instead of a failure that says so.
  #
  # The level of assurance is read like the rest and refused when absent, where
  # a reader could have ignored an element France never echoes: `R-EDM-REQ-C036`
  # is FATAL, so a request that omits it is not one a correspondent may send.
  # The two optional attributes are read so that the journal of article 17
  # records the subject as it circulated, and not as this application would have
  # written it.
  def natural_person
    person = slot_content('NaturalPerson', query, './sdg:Person')

    NaturalPerson.new(
      level_of_assurance: text_at(person, './sdg:LevelOfAssurance'),
      eidas_identifier: text_at_without_leading_blanks(person, './sdg:Identifier'),
      family_name: text_at(person, './sdg:FamilyName'),
      given_name: text_at(person, './sdg:GivenName'),
      date_of_birth: normalised_text_at(person, './sdg:DateOfBirth'),
      place_of_birth: text_at(person, './sdg:PlaceOfBirth'),
      gender: text_at(person, './sdg:Gender'),
    ).validate!(:request_beneficiary, error: UnreadableMessageError)
  end

  # `R-EDM-REQ-C043` matches on `normalize-space(text())`, which trims both
  # ends, where `text_at` trims neither. `strip` and not a transposition of
  # `normalize-space`: a date the model accepts carries no inner blank, so
  # squeezing those would never change an outcome.
  def normalised_text_at(scope, path) = text_at(scope, path)&.strip

  # The head alone, because that is all `R-EDM-REQ-C040` and `C051` admit:
  # they carry no `^` but they do carry a `$`, so anything may precede the
  # identifier and nothing may follow it. Run against Saxon, the engine that
  # plays the rules, ` ES/AT/02635542Y` satisfies C040 and `ES/AT/02635542Y `
  # does not. Trimming the tail too would have France accept what a FATAL rule
  # refuses.
  #
  # What precedes is trimmed rather than tolerated: the rule admits any prefix
  # at all, `xxES/AT/02635542Y` included, and `EidasIdentified` deliberately
  # keeps its `\A` anchor against that. Blanks are the one prefix that carries
  # no claim, so they are removed rather than made to fail.
  #
  # Applied to the identifiers alone and not to every reading — no rule
  # normalises `sdg:FamilyName` or `sdg:LegalName`, which the journal of
  # article 17 must record exactly as they circulated.
  def text_at_without_leading_blanks(scope, path) = text_at(scope, path)&.lstrip

  # `R-EDM-REQ-S047`: the slot value carries an `sdg:LegalPerson` of the `p4s`
  # namespace. The symmetry with the person above stops at the slot: a natural
  # person travels in a request as `sdg:Person` and in a response as
  # `sdg:NaturalPerson`, where an organisation is an `sdg:LegalPerson` on both
  # sides.
  def legal_person
    organisation = slot_content('LegalPerson', query, './sdg:LegalPerson')

    LegalPerson.new(
      eidas_identifier: text_at_without_leading_blanks(organisation, './sdg:LegalPersonIdentifier'),
      legal_name: text_at(organisation, './sdg:LegalName'),
      identifiers: legal_identifiers(organisation),
    ).validate!(:request_legal_person, error: UnreadableMessageError)
  end

  # The optional identifiers of chapter 4.5.1 — nought or more, no rule
  # numbering that cardinality — keyed by the scheme `R-EDM-REQ-C054` requires
  # each of them to name. One naming none is refused rather than filed under a
  # nil key, where it would designate nothing. That the scheme is one the code
  # list publishes is `LegalPerson`'s to say, `R-EDM-REQ-C055` being fatal.
  #
  # Two identifiers of one scheme leave only the last, and that is deliberate:
  # `R-EDM-REQ-C054` asserts the attribute's presence and nothing more, the
  # schema admitting `maxOccurs="unbounded"`, so such a request is conformant
  # and refusing it would invent a rule. What is lost is a column of the
  # journal — `regrep_body` keeps the message whole, and the response echoes
  # none of these identifiers, `R-EDM-RESP-S042` admitting only the eIDAS one
  # and the legal name.
  def legal_identifiers(organisation)
    all(organisation, './sdg:Identifier').to_h do |identifier|
      scheme = require_content(attribute(identifier, 'schemeID'),
        'parsers.evidence_request.legal_identifier_without_scheme')

      [scheme, identifier.text]
    end
  end

  # Everything refused here leaves the correspondent no answer at all: an
  # `EDM:ERR:0003` names the requester by copying back its identifier, its
  # scheme, its name and the language of that name, and `R-EDM-ERR-C010`,
  # `C009`, `C027`, `C028` and `C029` are FATAL on each of them. Refusing a
  # value by signing a message that carries it is not a refusal. `sdg:Name`
  # cannot be dropped either, `AgentType` making it `minOccurs="1"`.
  #
  # `R-EDM-REQ-C011` and the chapter behind `AGENT_IDENTIFIER_REQUIRED` are
  # refused here for the same reason, one step earlier: an identifier a request
  # never carried, or one naming no scheme, is a value the answer would have to
  # copy back and has not got.
  def build_requester(agent)
    identifier = require_agent_identifier(agent, :agent)
    # A SIRET is digits, and a reader that parsed numbers would drop its
    # leading zero. Read as text, always. Read after the rules above and not
    # before them: an identifier written empty breaks none of them — `C012`
    # measures a length no value is too short for — so the refusal that names
    # no rule comes last, once every rule that could have named one has passed.
    id = require_content(identifier.text, 'parsers.evidence_request.agent_without_id')

    # Every name the agent carries, and not the first alone: `AgentType` makes
    # them `1..n`, and the contexts of `C092`, `C109` and `C108` are the name
    # element and its attribute, so a second one is judged as much as the first.
    # The first is what the answer names, the schema sequencing them and no rule
    # choosing between them.
    name = require_agent_names(agent, :agent).first

    EvidenceRequester.new(
      id:, type_id: attribute(identifier, 'schemeID'),
      name: name.text,
      language: attribute(name, 'lang'),
      # Read rather than defaulted: `Address` says `FR`, which is exactly the
      # wrong answer about a foreign requester.
      address: Address.new(country: agent_country(agent)),
    )
  end
end
