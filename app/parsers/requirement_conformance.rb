# Chapter 4.6 on the `Requirements` slot of a received request.
class RequirementConformance < RequestConformance
  include AgentConformance

  # `R-EDM-REQ-C008`, copied from the Schematron dot for dot. Its assertion
  # escapes the point of the optional midfix and no other, so every remaining
  # `.` matches any character. `Requirement::IDENTIFIER` escapes them,
  # deliberately: it governs what France sends, where this governs what France
  # may refuse, and refusing what a FATAL rule admits is the failure to avoid.
  #
  # Lower-case hexadecimal, the assertion carrying no `i` flag; `matches()`
  # without `m` reads `^` and `$` as the ends of the string, which in Ruby are
  # `\A` and `\z`.
  REQUIREMENT_IDENTIFIER = %r{\Ahttps://sr(?:\.[a-zA-Z]+)?.oots.tech.ec.europa.eu/requirements/
                              [a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}\z}x

  # `R-EDM-REQ-C010`/`C009` judge the language of the name, `C094`/`C093` that of
  # the description.
  REQUIREMENT_WORDINGS = { 'Name' => :requirement_name, 'Description' => :requirement_description }.freeze

  # `R-EDM-REQ-S038`: the assertion, and not its message. The message reads
  # « MUST contain 'sdg:Identifier', 'sdg:Name' and 'sdg:Description' », where
  # the test — `count(sdg:Name) + count(sdg:Identifier) + count(sdg:Description) = count(child::*)`
  # — requires none of the three.
  REQUIREMENT_CHILDREN = %w[Name Identifier Description].freeze

  # `R-EDM-REQ-S011` numbers the slot, and nothing numbers its elements.
  #
  # Each element owes `R-EDM-REQ-S037`, applied here rather than passed over: its context is the
  # `rim:Element`, which exists, so the assertion fires on it.
  #
  # `slot_elements` raises on an absent slot under a sentence that names no rule,
  # where `S011` is what refuses it: the parser counts `REQUIRED_SLOTS` first.
  def validate!
    slot_elements('Requirements', request).each do |element|
      required = all(element, './sdg:Requirement')
      refuse('R-EDM-REQ-S037', 'parsers.evidence_request.element_without_requirement') if required.empty?

      required.each do |requirement|
        require_requirement_identifier(requirement)
        require_requirement_wordings(requirement)
        require_requirement_children(requirement)
      end
    end

    self
  end

  private

  # The context of `R-EDM-REQ-C008` is the identifier itself, so a requirement
  # carrying none triggers no assertion.
  #
  # `squish` is `normalize-space`, which the assertion applies before matching.
  def require_requirement_identifier(requirement)
    all(requirement, './sdg:Identifier').each do |identifier|
      id = identifier.text.squish
      next if id.match?(REQUIREMENT_IDENTIFIER)

      refuse('R-EDM-REQ-C008', 'parsers.evidence_request.requirement_id_unexpected',
        id: id.presence || I18n.t('parsers.evidence_request.unnamed_requirement_id'))
    end
  end

  # Every wording and not the first alone: `RequirementType` makes `sdg:Name`
  # `1..n` and `sdg:Description` `0..n`; `C010` and `C094` judge each element,
  # `C009` and `C093` its `lang`.
  def require_requirement_wordings(requirement)
    REQUIREMENT_WORDINGS.each do |element_name, wording|
      all(requirement, "./sdg:#{element_name}").each { |element| require_language(element, wording) }
    end
  end

  def require_requirement_children(requirement)
    refuse_unexpected_children(requirement, REQUIREMENT_CHILDREN, 'R-EDM-REQ-S038',
      'parsers.evidence_request.requirement_unexpected_children')
  end
end
