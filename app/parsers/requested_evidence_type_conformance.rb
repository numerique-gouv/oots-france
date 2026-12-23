# Chapter 4.6 on the `sdg:DataServiceEvidenceType` a received request asks for,
# in the parts of it France never hands to anyone: its identifier, the language
# of each of its descriptions, and the format of each distribution it names.
class RequestedEvidenceTypeConformance < RequestConformance
  include AgentConformance

  # The contexts are the elements themselves, so a request carrying no type
  # triggers no assertion, and no rule counts them.
  def validate!
    all(query, RegRepShapeConformance::EVIDENCE_TYPES).each do |described|
      require_evidence_type_identifier(described)
      all(described, './sdg:Description').each { |description| require_language(description, :evidence_type_description) }
      require_published_formats(described)
    end

    self
  end

  private

  # `R-EDM-REQ-C106` tests `not(normalize-space(sdg:Identifier)='')` on the
  # evidence type: an element written blank breaks it, and so does one that is
  # not there at all, which `DataServiceEvidenceTypeType` leaves open with
  # `minOccurs="0"`.
  #
  # Not the `sdg:EvidenceTypeClassification` beside it: this identifier names the
  # type in the Evidence Broker's own terms and reaches nothing France writes.
  def require_evidence_type_identifier(described)
    return if text_at(described, './sdg:Identifier').to_s.squish.present?

    refuse('R-EDM-REQ-C106', 'parsers.evidence_request.evidence_type_without_identifier')
  end

  # `R-EDM-REQ-C033`, on every `sdg:Format`: the context carries no position
  # predicate, and a distribution naming no format triggers nothing. Compared
  # exactly, the assertion carrying no `i` flag.
  #
  # The value travels as `declared` and not as `format`, which `I18n` reserves
  # for its own use and raises on.
  def require_published_formats(described)
    all(described, './sdg:DistributedAs/sdg:Format').each do |format|
      next if OotsMediaType.valid?(format.text)

      refuse('R-EDM-REQ-C033', 'parsers.evidence_request.evidence_type_format_unpublished',
        declared: format.text.presence || I18n.t('parsers.evidence_request.unnamed_format'),
        admitted: OotsMediaType::CODES.join(', '))
    end
  end
end
