# Chapter 4.6 on the values a received request hands to the response France
# signs. Each is judged again in the response by a FATAL rule whose twin judges
# the request — `R-EDM-RESP-C017` for the classification, `C018` for the
# language of a title, `C028` and `C035` for the identifier — so a request that
# breaks one and is answered has France sign a message that breaks the other.
#
# `R-EDM-RESP-C019` asserts only that `@lang` is *there*, and
# `evidence_response.v2_0.xml.erb` writes the attribute unconditionally:
# `R-EDM-REQ-C029` is guarded by `C018` alone.
#
# `R-EDM-REQ-C041` and `C042` judge a scheme the response does not echo, but
# `C040` narrows its own context to `sdg:Identifier[@schemeID='eidas']`: the
# scheme decides which rule judges the value.
class EchoedValueConformance < RequestConformance
  include AgentConformance

  # No assertion counts the titles of an evidence type: the floor is the table of
  # chapter 4.5.1 §3.5, which gives `Title` `1..n`, and the XSD, where
  # `DataServiceEvidenceTypeType` makes it `minOccurs="1"`.
  #
  # Chapter 4.5.2 §3.3 describes `sdg:IsConformantTo` as carrying « optional
  # Title and Description », against its own table and `EvidenceTypeType`: the
  # table and the schema are what play.
  EVIDENCE_TYPE_TITLE_REQUIRED = 'TDD 4.5.1 §3.5: DataServiceEvidenceType title required'.freeze

  # `R-EDM-REQ-C027`, copied from the Schematron and not tightened: the points
  # the assertion leaves unescaped stay unescaped, and refusing what a FATAL rule
  # admits is the failure to avoid. The country segment is the `OOTS_Country`
  # code list plus the literal `oots` the alternation adds « for testing purposes
  # and agreed OOTS data models ».
  #
  # Lower-case hexadecimal and no `i` flag; `matches()` without `m` reads `^` and
  # `$` as the ends of the string, which in Ruby are `\A` and `\z`.
  #
  # `.source` and not the `Regexp` itself: interpolating a `Regexp` wraps it in
  # `(?-mix:…)`, which re-asserts its own flags and defeats the outer ones.
  EVIDENCE_TYPE_CLASSIFICATION = %r{\Ahttps://sr(?:\.[a-zA-Z]+)?.oots.tech.ec.europa.eu/evidencetypeclassifications/
                                    (?:#{Regexp.union(IdentifierScheme::UNREGISTERED_CODES).source})/
                                    [a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}\z}x

  # `R-EDM-REQ-C040` narrows itself to the eIDAS scheme, where `C051` judges
  # every `sdg:LegalPersonIdentifier` there is. The 1.2 line drops that predicate
  # from `C040`, to no effect: `C041` and `C042` have already refused any other
  # scheme.
  SUBJECT_IDENTIFIERS = {
    'NaturalPerson' => {
      path: "#{DescribedPersonConformance::SUBJECT}/sdg:Identifier[@schemeID='#{IdentifierScheme::EIDAS}']",
      rule: 'R-EDM-REQ-C040',
    }.freeze,
    'LegalPerson' => {
      path: "#{DescribedPersonConformance::LEGAL_SUBJECT}/sdg:LegalPersonIdentifier",
      rule: 'R-EDM-REQ-C051',
    }.freeze,
  }.freeze

  # The scheme first: running it first is what honours the `[@schemeID='eidas']`
  # of `C040`'s context.
  def validate!
    require_beneficiary_identifier_scheme
    require_conformant_subject_identifiers
    require_conformant_evidence_types

    self
  end

  private

  # `R-EDM-REQ-C041` and `C042` fire on the identifier and not on the slot, so a
  # request carrying no identifier breaks neither: chapter 2.1 §2.3.1.2 provides
  # for an identity established in the requester's own country.
  #
  # `nil?` and not `blank?`: `C041` asserts the attribute's presence, so one
  # written empty satisfies it and falls to `C042`.
  def require_beneficiary_identifier_scheme
    slot = find_slot('NaturalPerson', query)
    return if slot.nil?

    all(slot, './rim:SlotValue/sdg:Person/sdg:Identifier').each do |identifier|
      scheme = attribute(identifier, 'schemeID')
      refuse('R-EDM-REQ-C041', 'parsers.evidence_request.beneficiary_identifier_without_scheme') if scheme.nil?
      next if scheme == IdentifierScheme::EIDAS

      refuse('R-EDM-REQ-C042', 'parsers.evidence_request.beneficiary_scheme_unexpected',
        scheme:, expected: IdentifierScheme::EIDAS)
    end
  end

  # Walked from `query` rather than through `slot_content`: these rules, whose
  # contexts are the elements themselves, have nothing to say of a request
  # carrying no evidence type.
  def require_conformant_evidence_types
    all(query, RegRepShapeConformance::EVIDENCE_TYPES).each do |described|
      require_expected_classification(described)
      require_conformant_titles(all(described, './sdg:Title'))
    end
  end

  # Every title and not the first alone: the contexts are the element and its
  # attribute, and the schema admits `1..n`. `R-EDM-REQ-C029` and `C028` are the
  # pair `require_language` reads.
  def require_conformant_titles(titles)
    refuse(EVIDENCE_TYPE_TITLE_REQUIRED, 'parsers.evidence_request.evidence_type_without_title') if titles.empty?

    titles.each { |title| require_language(title, :evidence_type_title) }
  end

  # The context of `R-EDM-REQ-C027` is the element itself, so a type carrying no
  # classification triggers no assertion.
  #
  # Raw: this assertion applies no `normalize-space` before matching, so a value
  # padded with blanks breaks it and is refused rather than trimmed into
  # conformance.
  #
  # `R-EDM-REQ-C115` judges the same element under `CAUTION`, and so refuses
  # nothing: an acceptance URL is served.
  def require_expected_classification(described)
    all(described, './sdg:EvidenceTypeClassification').each do |classification|
      next if classification.text.match?(EVIDENCE_TYPE_CLASSIFICATION)

      refuse('R-EDM-REQ-C027', 'parsers.evidence_request.evidence_type_classification_unexpected',
        classification: classification.text.presence || I18n.t('parsers.evidence_request.unnamed_classification'))
    end
  end

  # The contexts are the elements, so a person with no identifier breaks neither
  # rule: chapter 2.1 §2.3.1.2 provides for an identity established in the
  # requester's own country.
  #
  # The value is read raw: the assertion normalises nothing, and its missing `^`
  # is what admits a leading blank.
  def require_conformant_subject_identifiers
    SUBJECT_IDENTIFIERS.each_value do |judged|
      all(query, judged.fetch(:path)).each do |identifier|
        next if identifier.text.match?(IdentifierScheme::EIDAS_IDENTIFIER)

        refuse(judged.fetch(:rule), 'parsers.evidence_request.subject_identifier_country_unknown',
          identifier: identifier.text.presence || I18n.t('parsers.evidence_request.unnamed_subject_identifier'))
      end
    end
  end
end
