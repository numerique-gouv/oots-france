# The requester travels here as a single agent, not a collection: the TDD
# reverse the two between a request and a response.
class EvidenceResponseParser
  include SlotReading
  include EvidenceMetadataReading
  include EvidencePackagingConformance
  include EvidenceAssociationConformance

  # The two values `R-EDM-RESP-S006` allows. A success may also carry nothing at
  # all, which chapter 4.10 §2.1 has mean that no evidence matches.
  SUCCESS = 'urn:oasis:names:tc:ebxml-regrep:ResponseStatusType:Success'.freeze
  UNAVAILABLE = 'urn:oasis:names:tc:ebxml-regrep:ResponseStatusType:Unavailable'.freeze
  STATUSES = [SUCCESS, UNAVAILABLE].freeze

  # `R-EDM-RESP-S009` to `-S013`, each exactly once: the rules count them.
  REQUIRED_SLOTS = {
    'SpecificationIdentifier' => 'R-EDM-RESP-S009',
    'EvidenceResponseIdentifier' => 'R-EDM-RESP-S010',
    'IssueDateTime' => 'R-EDM-RESP-S011',
    'EvidenceProvider' => 'R-EDM-RESP-S012',
    'EvidenceRequester' => 'R-EDM-RESP-S013',
  }.freeze

  OBJECT_LIST = './rim:RegistryObjectList'.freeze

  EVIDENCE_OBJECTS = "#{OBJECT_LIST}//rim:RegistryObject[not(rim:RegistryObjectList)]".freeze

  AVAILABLE_AT_SLOT = 'ResponseAvailableDateTime'.freeze
  AVAILABLE_AT = "./rim:Slot[@name='#{AVAILABLE_AT_SLOT}']/rim:SlotValue/rim:Value".freeze

  # `R-EDM-RESP-S016` compares two counts — the named children against every
  # child — so what it refuses can only be named by taking the complement.
  EXPECTED_CHILDREN = [*REQUIRED_SLOTS.keys, AVAILABLE_AT_SLOT]
    .map { |name| "./rim:Slot[@name='#{name}']" }
    .push('./rim:RegistryObjectList')
    .join(' | ').freeze

  # `R-EDM-RESP-S004`, copied from the Schematron rather than tightened: the rule
  # constrains neither the version nibble nor the variant one, so asking for
  # RFC 4122 in full would report a violation the specification does not state.
  REQUEST_IDENTIFIER = /\Aurn:uuid:\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/i

  # `R-EDM-RESP-C004` and `-C005` look for this shape and say nothing of the day
  # being a real one, so `2026-02-30T…` breaks neither.
  DATE_TIME = /\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}/

  attr_reader :specification

  def initialize(document, specification: EdmSpecification.preferred)
    @specification = specification
    @response = at(document, '/query:QueryResponse')
    raise UnreadableMessageError, I18n.t('parsers.not_a_query_response') if @response.nil?
  end

  # The rules of chapter 4.6 judged on the response alone, all `FATAL` and none of
  # them refused: the chapter assigns the duty of validating to nobody and
  # attaches no `EDM:ERR:*` code to a receiver, and chapter 4.5.3 opens no error
  # path from a portal back to a provider. A name in `!` would invite the next
  # reader to make it refuse.
  #
  # `expected` is the version the exchange runs on, which chapter 4.7 §2.6.2 has
  # request and response of one exchange share: `R-EDM-RESP-C002` fixes a
  # different literal on each line, and a response held to the line its own
  # request was written in makes a correspondent's drift visible. A response no
  # exchange could be correlated to is judged in its own version.
  def violations(expected: nil)
    [
      *declaration_violations(expected || specification),
      *packaging_violations,
      *association_violations,
    ].compact
  end

  def request_id = attribute(response, 'requestId')

  def response_id = text_at(response, "./rim:Slot[@name='EvidenceResponseIdentifier']/rim:SlotValue/rim:Value")

  def unavailable? = attribute(response, 'status') == UNAVAILABLE

  def succeeded? = attribute(response, 'status') == SUCCESS

  # Chapter 4.10 §2.1, step 11: « Absences of any evidence is encoded as a
  # RegistryObjectList that does not contain any RegistryObject elements ». The
  # list must be there: its absence breaks `R-EDM-RESP-S007` and says nothing. In
  # 2.0 the objects sit in the nested list of each package, which chapter 4.5.2
  # §2.1 lets be empty « if no matching Evidence is available » although
  # `R-EDM-RESP-S047` refuses it.
  #
  # Read on the shape and not on the version the response announces: a wrong
  # announcement would otherwise look one level too deep and miss the evidence a
  # flat list carries.
  def matches_nothing?
    succeeded? && at(response, OBJECT_LIST).present? && all(response, EVIDENCE_OBJECTS).empty?
  end

  # `R-EDM-RESP-S045` requires the slot on a deferral and `R-EDM-RESP-S014`
  # forbids it anywhere else.
  #
  # Nil rather than refusing: refusing the message over its date would settle the
  # exchange as unreadable.
  #
  # `Date.iso8601` first, and not for its value: `Time.zone.iso8601` rolls a day
  # that does not exist into the next month, so `2026-02-30` comes back as the
  # 2nd of March. It refuses with `Date::Error`, itself an `ArgumentError`.
  def response_available_at
    return unless unavailable?

    announced = text_at(response, AVAILABLE_AT)
    return if announced.blank?

    Date.iso8601(announced)
    Time.zone.iso8601(announced)
  rescue ArgumentError
    nil
  end

  # A collection here, where the error carries a single agent: the TDD shape the
  # two slots differently.
  #
  # The identity comes back as read and never validated, so it can be the empty
  # pair `EbmsIdentity` otherwise refuses: nothing that addresses a message may
  # take it unchecked.
  def provider
    agent = slot_elements('EvidenceProvider', response)
      .filter_map { |element| at(element, './sdg:Agent') }
      .find { |candidate| text_at(candidate, './sdg:Classification') == EvidenceProvider::PROVIDER }

    build_provider(agent) if agent
  end

  def provider_country = provider&.address&.country

  def requester
    agent = slot_content('EvidenceRequester', response, './sdg:Agent')
    identifier = at(agent, './sdg:Identifier')
    name = at(agent, './sdg:Name')

    EvidenceRequester.new(
      id: require_content(identifier&.text, 'parsers.evidence_response.requester_without_id'),
      type_id: require_content(attribute(identifier, 'schemeID'), 'parsers.evidence_response.requester_without_scheme'),
      name: name&.text,
      language: attribute(name, 'lang'),
    )
  end

  private

  attr_reader :response

  def declaration_violations(judged)
    [
      *missing_slots,
      unexpected_specification(judged),
      *unexpected_status,
      deferral_without_date,
      date_without_deferral,
      malformed_request_id,
      malformed_response_id,
      malformed_issue_date,
      malformed_available_date,
      provider_without_ep_agent,
      *provider_identifiers_without_scheme,
      missing_object_list,
      exception_in_a_success,
      *unexpected_children,
    ]
  end

  # `find_slot` stops at the first, which is exactly the cardinality the rules
  # check.
  def named_slots(name) = all(response, "./rim:Slot[@name='#{name}']")

  def missing_slots
    REQUIRED_SLOTS.filter_map do |name, rule|
      violation(rule, 'slot_required', name:) unless named_slots(name).one?
    end
  end

  def unexpected_specification(expected)
    within_slot('SpecificationIdentifier') do |declared|
      next if declared == expected.identifier

      violation('R-EDM-RESP-C002', 'unexpected_specification',
        announced: named(declared, 'absent_specification'), expected: expected.identifier)
    end
  end

  # An absent status breaks `R-EDM-RESP-S005` and `-S006` both: XPath compares a
  # missing attribute as an empty node set, so `@status='…Success'` is false there
  # too.
  def unexpected_status
    declared = attribute(response, 'status')
    return [] if STATUSES.include?(declared)

    [
      (violation('R-EDM-RESP-S005', 'absent_status') if declared.nil?),
      violation('R-EDM-RESP-S006', 'unexpected_status', announced: named(declared, 'absent_value')),
    ]
  end

  # `R-EDM-RESP-S045` and `R-EDM-RESP-S014` are one another's converse.
  def deferral_without_date
    return if !unavailable? || named_slots(AVAILABLE_AT_SLOT).one?

    violation('R-EDM-RESP-S045', 'deferral_without_date', name: AVAILABLE_AT_SLOT)
  end

  def date_without_deferral
    return if unavailable? || named_slots(AVAILABLE_AT_SLOT).none?

    violation('R-EDM-RESP-S014', 'date_without_deferral', name: AVAILABLE_AT_SLOT)
  end

  # `R-EDM-RESP-S003` and `-S004` never fire together: `-S004` is asserted against
  # the attribute node itself, so a response carrying no `@requestId` leaves it
  # silent, while `-S003` is asserted against the response.
  def malformed_request_id
    declared = request_id&.strip
    return violation('R-EDM-RESP-S003', 'absent_request_id') if declared.nil?
    return if declared.match?(REQUEST_IDENTIFIER)

    violation('R-EDM-RESP-S004', 'request_id_not_a_uuid', id: named(declared, 'absent_value'))
  end

  # `R-EDM-RESP-C003`, on the bare UUID the slot carries — the `urn:uuid:`
  # prefix belongs to the attribute above and to nothing else here.
  def malformed_response_id
    within_slot('EvidenceResponseIdentifier') do |declared|
      next if declared.match?(Exchange::UUID)

      violation('R-EDM-RESP-C003', 'response_id_not_a_uuid', id: named(declared, 'absent_value'))
    end
  end

  def malformed_issue_date
    within_slot('IssueDateTime') do |declared|
      next if declared.match?(DATE_TIME)

      violation('R-EDM-RESP-C004', 'issue_date_not_a_date_time', value: named(declared, 'absent_date'))
    end
  end

  # `R-EDM-RESP-C005`, asked of any response carrying the slot and not of a
  # deferral only: the rule hangs on the slot.
  def malformed_available_date
    within_slot(AVAILABLE_AT_SLOT) do |declared|
      next if declared.match?(DATE_TIME)

      violation('R-EDM-RESP-C005', 'available_date_not_a_date_time', value: named(declared, 'absent_date'))
    end
  end

  # `R-EDM-RESP-C046`: one agent classified `EP`, and one only. The rule hangs on
  # the `rim:SlotValue`, so a slot carrying none is judged too.
  def provider_without_ep_agent
    found = find_slot('EvidenceProvider', response)
    return if found.nil?

    agents = all(found, "./rim:SlotValue/rim:Element/sdg:Agent[sdg:Classification='#{EvidenceProvider::PROVIDER}']")

    violation('R-EDM-RESP-C046', 'no_single_ep_agent') unless agents.one?
  end

  # `R-EDM-RESP-C006` hangs on the identifier, not on the slot: one violation for
  # each identifier naming no scheme.
  #
  # Absent and not blank: the rule asserts `@schemeID`, which XPath answers on
  # the attribute node alone, so `schemeID=""` satisfies it. Asking `present?`
  # would accuse a correspondent of a breach the Schematron clears.
  def provider_identifiers_without_scheme
    all(response, "./rim:Slot[@name='EvidenceProvider']/rim:SlotValue/rim:Element/sdg:Agent/sdg:Identifier")
      .select { |identifier| attribute(identifier, 'schemeID').nil? }
      .map { |identifier| violation('R-EDM-RESP-C006', 'provider_identifier_without_scheme', id: identifier.text) }
  end

  # `R-EDM-RESP-S007` requires the object list a response must have, where `-S016`
  # forbids the children it may not have.
  def missing_object_list
    return if at(response, OBJECT_LIST)

    violation('R-EDM-RESP-S007', 'no_object_list')
  end

  # `R-EDM-RESP-S008`. Its published assertion holds only where an `rs:Exception`
  # contains another one, its test being evaluated against the exception itself:
  # what is applied here is what the rule says, an answer that succeeded carries
  # no exception.
  def exception_in_a_success
    return unless succeeded?
    return if at(response, './rs:Exception').nil?

    violation('R-EDM-RESP-S008', 'exception_in_a_success')
  end

  def unexpected_children
    (all(response, './*') - all(response, EXPECTED_CHILDREN)).map do |child|
      violation('R-EDM-RESP-S016', 'unexpected_child', name: child_name(child))
    end
  end

  def child_name(child)
    attribute(child, 'name') || [child.namespace&.prefix, child.name].compact.join(':')
  end

  # A rule about content speaks only of a slot that is there: its absence is
  # already said by the rule requiring it. A slot present and empty is judged all
  # the same: the Schematron hangs those assertions on the value element.
  def within_slot(name)
    found = find_slot(name, response)

    yield(text_at(found, './rim:SlotValue/rim:Value').to_s.strip) if found
  end

  def named(declared, key) = declared.presence || I18n.t("parsers.evidence_response.#{key}")

  def violation(rule, key, **)
    BusinessRuleViolation.new(rule:, description: I18n.t("parsers.evidence_response.#{key}", **))
  end

  def build_provider(agent)
    identifier = at(agent, './sdg:Identifier')

    EvidenceProvider.new(
      identifier: EbmsIdentity.new(id: identifier&.text, type_id: attribute(identifier, 'schemeID')),
      address: Address.new(country: agent_country(agent)),
    )
  end
end
