# Chapter 4.6 on the `EvidenceProviderClassification` slot of a received request.
#
# `R-EDM-REQ-S014` counts the slot under `CAUTION`, where the rules counting the
# required slots are `FATAL`: it is read through `optional_slot_elements`, and
# stays out of `EvidenceRequestParser::REQUIRED_SLOTS`.
class ClassificationConformance < RequestConformance
  include AgentConformance

  # `R-EDM-REQ-C097`, copied from the Schematron dot for dot. Its assertion
  # escapes the point of the optional environment midfix and no other, so every
  # other `.` matches any character: refusing what a FATAL rule admits is the
  # failure to avoid.
  #
  # The assertion carries no `i` flag, and `matches()` without `m` reads `^` and
  # `$` as the ends of the string, which in Ruby are `\A` and `\z`.
  CLASSIFICATION_SCHEME = %r{\Ahttps://sr(?:\.[a-zA-Z]+)?.oots.tech.ec.europa.eu/codelists/[A-Z]{2}/[A-Za-z0-9]{2,50}\z}

  # `R-EDM-REQ-C099` matches the last segment of the `schemeID` without
  # normalising: a `schemeID` ending in a blank breaks this rule alone.
  SCHEME_SHORT_NAME = /\A[A-Za-z0-9]{2,50}\z/

  # Each element owes `R-EDM-REQ-S041`, applied here rather than passed over: its context is the
  # `rim:Element`, which exists, so the assertion fires on it.
  def validate!
    optional_slot_elements('EvidenceProviderClassification', request).each do |element|
      classifications = all(element, './sdg:EvidenceProviderClassification')
      refuse('R-EDM-REQ-S041', 'parsers.evidence_request.element_without_classification') if classifications.empty?

      classifications.each { |classification| require_conformant_classification(classification) }
    end

    self
  end

  private

  def require_conformant_classification(classification)
    require_classification_identifiers(classification)
    types = require_classification_type(classification)
    require_supported_values(classification, types)
    require_code_list_expression(classification) if types.include?(EvidenceProviderClassification::CODE_LIST)
    require_classification_descriptions(classification)
  end

  # `R-EDM-REQ-C019` on each identifier, then the three rules its `@schemeID`
  # carries. Every context is the element or below it, so a classification naming
  # no identifier breaks none of them.
  def require_classification_identifiers(classification)
    all(classification, './sdg:Identifier').each do |identifier|
      require_classification_uuid(identifier)
      require_classification_scheme(identifier)
    end
  end

  # `squish` is `normalize-space`, which the assertion applies before matching.
  def require_classification_uuid(identifier)
    id = identifier.text.squish
    return if id.match?(EvidenceProviderClassification::IDENTIFIER)

    refuse('R-EDM-REQ-C019', 'parsers.evidence_request.classification_id_not_a_uuid',
      id: id.presence || I18n.t('parsers.evidence_request.unnamed_classification_id'))
  end

  # `C097` and `C098` have the attribute for context and say nothing of an
  # identifier carrying none, where `C099` narrows its own context to
  # `sdg:Identifier[@schemeID]` and reads the attribute raw.
  #
  # `C098` names the `schemeID` as received and not the segment read out of it:
  # that segment is empty in the cases that fail most often.
  def require_classification_scheme(identifier)
    scheme = attribute(identifier, 'schemeID')
    return if scheme.nil?

    refuse('R-EDM-REQ-C097', 'parsers.evidence_request.classification_scheme_unexpected', scheme:) unless scheme.squish.match?(CLASSIFICATION_SCHEME)
    refuse('R-EDM-REQ-C098', 'parsers.evidence_request.classification_country_unknown', scheme:) unless IdentifierScheme.oots_country?(scheme)
    return if scheme.split('/').last.to_s.match?(SCHEME_SHORT_NAME)

    refuse('R-EDM-REQ-C099', 'parsers.evidence_request.classification_scheme_name_unexpected', scheme:)
  end

  # `R-EDM-REQ-C020` reads `normalize-space(sdg:Type)`, the string of the first
  # element, where `C095` and the `[sdg:Type='codelist']` predicates of `C096`,
  # `C100` and `C101` compare with an `=` that is existential over them all.
  def require_classification_type(classification)
    declared = all(classification, './sdg:Type')
    refuse('R-EDM-REQ-C020', 'parsers.evidence_request.classification_without_type') if declared.first&.text.to_s.squish.empty?

    types = declared.map(&:text)
    return types if types.intersect?(EvidenceProviderClassification::TYPES)

    refuse('R-EDM-REQ-C095', 'parsers.evidence_request.classification_type_unexpected', type: types.first)
  end

  # `R-EDM-REQ-C023`: at least one `sdg:SupportedValue`, none of them empty after
  # `normalize-space`; `C105`: exactly one, « along the answer chosen by the user ».
  #
  # `C102` is never named in a refusal: its assertion is word for word `C023`'s,
  # under a context restricted to the three published types.
  def require_supported_values(classification, types)
    values = all(classification, './sdg:SupportedValue')
    refuse('R-EDM-REQ-C023', 'parsers.evidence_request.classification_without_supported_value') if values.empty?
    refuse('R-EDM-REQ-C023', 'parsers.evidence_request.classification_supported_value_empty') if values.any? { |value| value.text.squish.empty? }
    refuse('R-EDM-REQ-C105', 'parsers.evidence_request.classification_values_counted', count: values.size) unless values.one?

    require_value_element(values, 'StringValue', 'R-EDM-REQ-C103') if types.intersect?(EvidenceProviderClassification::STRING_TYPES)
    require_value_element(values, 'BooleanValue', 'R-EDM-REQ-C104') if types.include?('boolean')
  end

  # Every supported value, and not the first alone: the context of `C103` and
  # `C104` is the `sdg:SupportedValue` element, and both assert the presence of
  # a child and nothing of its content.
  def require_value_element(values, name, rule)
    values.each do |value|
      next if at(value, "./sdg:#{name}")

      refuse(rule, "parsers.evidence_request.classification_value_without_#{name.underscore}")
    end
  end

  # `R-EDM-REQ-C096` on the `schemeID` of the identifier, `C100` and `C101` on
  # the value expression, for the type `codelist` alone.
  #
  # `C096` reads `sdg:Identifier/@schemeID`, which is the first such attribute
  # in document order and not the first identifier's.
  #
  # `C101` matches on `sdg:ValueExpression/text()` raw, after `lower-case`: a
  # single blank in front breaks it.
  def require_code_list_expression(classification)
    scheme = all(classification, './sdg:Identifier').filter_map { |identifier| attribute(identifier, 'schemeID') }.first
    refuse('R-EDM-REQ-C096', 'parsers.evidence_request.classification_without_scheme') if scheme.to_s.empty?

    expression = text_at(classification, './sdg:ValueExpression')
    refuse('R-EDM-REQ-C100', 'parsers.evidence_request.classification_without_value_expression') if expression.to_s.squish.empty?
    return if expression.to_s.downcase.start_with?('https://')

    refuse('R-EDM-REQ-C101', 'parsers.evidence_request.classification_expression_not_https', expression:)
  end

  # `R-EDM-REQ-C022` and `C021`: the language of each description, absent or
  # blank under the first and outside the code list under the second.
  def require_classification_descriptions(classification)
    all(classification, './sdg:Description').each do |description|
      require_language(description, :classification_description)
    end
  end
end
