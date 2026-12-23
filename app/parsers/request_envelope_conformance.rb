# Chapter 4.6 on the envelope of a received request: the element the document
# opens on, and the four literals the chapter admits one value each for.
#
# `require_query_request` is called from the constructor of the parser, and its
# refusal carries no answer: a document that is not a query request names no
# requester to address, no identifier to echo and no version to answer in, so
# the journal is its only trace. What `validate!` refuses goes back in an
# `EDM:ERR:0003`.
class RequestEnvelopeConformance < RequestConformance
  # `R-EDM-REQ-C002`, transcribed whole rather than tightened: it carries neither
  # `^` nor `$` and stops at the seconds, so a reader asking for `xsd:dateTime`
  # in full would refuse values the rule accepts.
  ISSUE_DATE_TIME = /[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}/

  # `R-EDM-REQ-C024` and `C025` admit one value each and no other.
  FIXED_ATTRIBUTES = {
    './query:ResponseOption' => {
      attribute: 'returnType', value: 'LeafClassWithRepositoryItem', rule: 'R-EDM-REQ-C024',
      key: 'parsers.evidence_request.return_type_unexpected',
    }.freeze,
    './query:Query' => {
      attribute: 'queryDefinition', value: 'DocumentQuery', rule: 'R-EDM-REQ-C025',
      key: 'parsers.evidence_request.query_definition_unexpected',
    }.freeze,
  }.freeze

  # `name` is the local name in Nokogiri, where the assertion says `local-name()`
  # explicitly; the root is fetched by `/*` rather than through
  # `Nokogiri::XML::Document#root`, as the rules' `/node()` does.
  def require_query_request(root)
    unless root&.name == 'QueryRequest'
      refuse('R-EDM-REQ-S001', 'parsers.evidence_request.not_a_query_request',
        root: root&.name.presence || I18n.t('parsers.evidence_request.unnamed_root'))
    end

    refuse('R-EDM-REQ-S002', 'parsers.evidence_request.request_namespace_unexpected',
      namespace: root.namespace&.href.presence || I18n.t('parsers.evidence_request.unnamed_namespace'),
      expected: NAMESPACES.fetch('query'))
  end

  # The specification first: every other rule of the chapter is applied in the
  # shape of the line the message announces, so a request whose announced version
  # is not the one it is read in is refused before anything is judged by the
  # wrong line's table.
  def validate!
    require_expected_specification
    require_issue_date_time
    require_fixed_attributes

    self
  end

  private

  # A slot contradicting the ebMS property is the inconsistency chapter 4.7
  # §2.6.2 has the receiver refuse, under the rule of the line the header
  # announced. A message with no property is read in the version of its own slot,
  # so this fires there only on a version France does not speak.
  def require_expected_specification
    declared = text_at(request, "./rim:Slot[@name='SpecificationIdentifier']/rim:SlotValue/rim:Value")
    return if declared == specification.identifier

    refuse('R-EDM-REQ-C001', 'parsers.evidence_request.unexpected_specification',
      announced: declared.presence || I18n.t('parsers.evidence_request.unnamed_specification'),
      expected: specification.identifier)
  end

  # The context is the `rim:Value` itself, so an absent slot triggers nothing,
  # and every value is judged, the assertion carrying no position predicate.
  #
  # `squish` is the `normalize-space` the assertion applies before matching.
  def require_issue_date_time
    all(request, "./rim:Slot[@name='IssueDateTime']/rim:SlotValue/rim:Value").each do |value|
      declared = value.text.squish
      next if declared.match?(ISSUE_DATE_TIME)

      refuse('R-EDM-REQ-C002', 'parsers.evidence_request.issue_date_time_malformed',
        date: declared.presence || I18n.t('parsers.evidence_request.unnamed_date'))
    end
  end

  # Each context is the element carrying the attribute, so a request omitting
  # `query:ResponseOption` breaks no rule here: the schema is what requires it.
  def require_fixed_attributes
    FIXED_ATTRIBUTES.each do |path, fixed|
      all(request, path).each do |node|
        declared = attribute(node, fixed.fetch(:attribute))
        next if declared == fixed.fetch(:value)

        refuse(fixed.fetch(:rule), fixed.fetch(:key), expected: fixed.fetch(:value),
          declared: declared.presence || I18n.t('parsers.evidence_request.unnamed_value'))
      end
    end
  end
end
