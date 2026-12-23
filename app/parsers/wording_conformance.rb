# Chapter 4.6: `R-EDM-REQ-C092`, which holds every wording of a received request
# to two characters, and `S058`, which forbids two of one language side by side.
# Neither has an ancestor in its context, so they reach the name of an agent,
# the description of a requirement, the title of an evidence type and the place
# of birth of the person alike: a walk over the document, and not a reading hung
# off each element. The readers that do visit some of those elements keep their
# own, more precise sentence: they run first, and this is the net under
# everywhere they do not go.
class WordingConformance < RequestConformance
  # The twenty-one names the 2.0.1 context lists, verbatim and in its order:
  # `$text_length > 1` for nineteen of them, and `> 0` for the two the
  # disjunction names besides. One table and not a list plus its exceptions: a
  # name in the second and not in the first would be dead without anything
  # saying so.
  MINIMUM_LENGTHS = {
    'Description' => 2, 'Name' => 2, 'Title' => 2, 'Note' => 2, 'EvidenceTypeClassification' => 2,
    'FullAddress' => 2, 'LocatorDesignator' => 1, 'PostCode' => 2, 'PostCityName' => 2, 'Thoroughfare' => 2,
    'PlaceOfBirth' => 2, 'TownOfBirth' => 2, 'PhoneNumber' => 2, 'EmailAddress' => 2, 'LegalPhoneNumber' => 2,
    'LegalEmailAddress' => 2, 'nonLatin' => 2, 'ValueExpression' => 2, 'StringValue' => 1, 'AttributeName' => 2,
    'AttributeValue' => 2,
  }.freeze

  # What the 1.2.5 context adds: the two wordings of
  # `JurisdictionDeterminationType`, a type the 2.0.1 profile marks « deleted in
  # TDD version 2.0 ».
  #
  # `JurisditionLevel` is spelled as the rule spells it, and not as the 1.2.0
  # schema does (`JurisdictionLevel`): the entry reaches no element of a
  # schema-valid document, and correcting the spelling would be inventing a
  # rule. Neither row is reachable anyway, `R-EDM-REQ-S045` refusing
  # `JurisdictionDeterminationType` under `sdg:DataServiceEvidenceType`, its only
  # home in the 1.2.0 profile: they stay because they are the rule as published.
  #
  # Derived by `merge`: a second list copied out by hand would drift from the
  # first in silence.
  EARLIER_LINE_MINIMUM_LENGTHS = MINIMUM_LENGTHS
    .merge('JurisdictionContext' => 2, 'JurisditionLevel' => 2)
    .freeze

  def initialize(request, specification:, requester_agent:)
    super(request, specification:)
    @requester_agent = requester_agent
  end

  # `squish` is `normalize-space`, which the assertion applies before measuring:
  # ` A ` is one character to the rule, and so is a name split over two lines.
  def validate!
    require_long_enough_wordings
    require_one_wording_per_language

    self
  end

  private

  attr_reader :requester_agent

  def require_long_enough_wordings
    unanswerable = unanswerable_wording_paths
    minimums = wording_minimum_lengths

    all(request, './/sdg:*').each do |wording|
      minimum = minimums[wording.name]
      next if minimum.nil? || unanswerable.include?(wording.path)

      require_long_enough(wording, minimum)
    end
  end

  # `R-EDM-REQ-S058`, whose context is `*[@lang]` — every element carrying that
  # attribute, of whatever namespace — and whose test counts the siblings sharing
  # its local name and its language, asking for exactly one.
  #
  # `@lang` and never `xml:lang`: the assertion names the attribute without a
  # namespace, so the `rim:LocalizedString` of a 1.2 `Procedure` slot, which
  # carries `xml:lang`, is not in its context.
  #
  # `local-name()` on both sides and no comparison of namespaces, as published:
  # an `sdg:Title` and an `x:Title` of one language are refused.
  def require_one_wording_per_language
    all(request, './/*[@lang]').group_by { |worded| [worded.parent.path, worded.name, attribute(worded, 'lang')] }
      .each do |(_parent, name, language), worded|
        next if worded.one?

        refuse('R-EDM-REQ-S058', 'parsers.evidence_request.wordings_share_a_language',
          name:, language: language.presence || I18n.t('parsers.evidence_request.unnamed_language'),
          count: worded.size)
      end
  end

  def require_long_enough(wording, minimum)
    value = wording.text.squish
    return if value.length >= minimum

    refuse('R-EDM-REQ-C092', wording_key(minimum), path: wording.path, value:)
  end

  def wording_minimum_lengths
    specification.jurisdiction_determination? ? EARLIER_LINE_MINIMUM_LENGTHS : MINIMUM_LENGTHS
  end

  def wording_key(minimum)
    return 'parsers.evidence_request.wording_empty' if minimum == 1

    'parsers.evidence_request.wording_too_short'
  end

  # `R-EDM-ERR-C027` measures the requester's name in the error response exactly
  # as `C092` measures it in the request, so a refusal over it would be signed
  # into a message breaking a FATAL rule of its own: these names are left to
  # `EvidenceRequestParser#build_requester`, even when `validate!` is called on
  # its own. The reading is ordered so that the requester is refused before
  # anything answers (`EvidenceProvision::RejectUnanswerableRequester`).
  #
  # Told apart by their path, which is unique in the document, where object
  # identity would depend on Nokogiri handing back the same instance twice.
  def unanswerable_wording_paths = all(requester_agent, './sdg:Name').map(&:path)
end
