# Chapter 4.6 on each person a received request describes: the subject of the
# evidence and the authorised representative, natural or legal. The chapter
# publishes one battery of rules four times over, the slot fixing which
# identifier applies.
class DescribedPersonConformance < RequestConformance
  SUBJECT = "./rim:Slot[@name='NaturalPerson']/rim:SlotValue/sdg:Person".freeze
  LEGAL_SUBJECT = "./rim:Slot[@name='LegalPerson']/rim:SlotValue/sdg:LegalPerson".freeze
  REPRESENTATIVE = "./rim:Slot[@name='AuthorizedRepresentative']/rim:SlotValue/sdg:Person".freeze
  LEGAL_REPRESENTATIVE = "./rim:Slot[@name='AuthorizedRepresentativeLegalPerson']/rim:SlotValue/sdg:LegalPerson".freeze

  # One assertion under ten identifiers, the slot saying which. Every context is
  # the element itself, so an absent one triggers nothing.
  #
  # `C090` is applied to the letter, though the schema gives `sdg:LegalPerson` no
  # `sdg:CurrentAddress`: moving it onto the `sdg:RegisteredAddress` its twin
  # `C056` judges would be inventing a rule.
  COUNTRY_CODES = {
    "#{SUBJECT}/sdg:CurrentAddress/sdg:AdminUnitLevel1" => 'R-EDM-REQ-C045',
    "#{SUBJECT}/sdg:Nationality" => 'R-EDM-REQ-C075',
    "#{SUBJECT}/sdg:CountryOfBirth" => 'R-EDM-REQ-C076',
    "#{SUBJECT}/sdg:CountryOfResidence" => 'R-EDM-REQ-C077',
    "#{LEGAL_SUBJECT}/sdg:RegisteredAddress/sdg:AdminUnitLevel1" => 'R-EDM-REQ-C056',
    "#{REPRESENTATIVE}/sdg:CurrentAddress/sdg:AdminUnitLevel1" => 'R-EDM-REQ-C067',
    "#{REPRESENTATIVE}/sdg:Nationality" => 'R-EDM-REQ-C078',
    "#{REPRESENTATIVE}/sdg:CountryOfBirth" => 'R-EDM-REQ-C079',
    "#{REPRESENTATIVE}/sdg:CountryOfResidence" => 'R-EDM-REQ-C080',
    "#{LEGAL_REPRESENTATIVE}/sdg:CurrentAddress/sdg:AdminUnitLevel1" => 'R-EDM-REQ-C090',
  }.freeze

  # The first of each pair has the person for context and tests
  # `not(normalize-space(sdg:LevelOfAssurance)='')`, so an absent element breaks
  # it as much as a blank one; the second has the element, and never fires when
  # there is none.
  LEVELS_OF_ASSURANCE = {
    LEGAL_SUBJECT => { required: 'R-EDM-REQ-C047', listed: 'R-EDM-REQ-C048' }.freeze,
    REPRESENTATIVE => { required: 'R-EDM-REQ-C058', listed: 'R-EDM-REQ-C059' }.freeze,
    LEGAL_REPRESENTATIVE => { required: 'R-EDM-REQ-C082', listed: 'R-EDM-REQ-C083' }.freeze,
  }.freeze

  # Both of each pair have the identifier element for context, so a person
  # carrying none breaks neither: chapter 2.1 §2.3.1.2 provides for an identity
  # established in the requester's own country. The first tests the bare
  # existence of `@schemeID`, so one written empty falls to the second.
  #
  # `C063` refuses `eidas2`, though its message says that value « can be used for
  # testing purposes »: the assertion is what plays, which leaves `C121`, `C122`,
  # `C123`, `C125` and `C127` unreachable.
  EIDAS_SCHEMES = {
    "#{LEGAL_SUBJECT}/sdg:LegalPersonIdentifier" =>
      { required: 'R-EDM-REQ-C052', fixed: 'R-EDM-REQ-C053' }.freeze,
    "#{REPRESENTATIVE}/sdg:Identifier" =>
      { required: 'R-EDM-REQ-C062', fixed: 'R-EDM-REQ-C063' }.freeze,
    "#{LEGAL_REPRESENTATIVE}/sdg:LegalPersonIdentifier" =>
      { required: 'R-EDM-REQ-C086', fixed: 'R-EDM-REQ-C087' }.freeze,
  }.freeze

  # `R-EDM-REQ-C061` and `C085`, the representative's halves of the assertion
  # `C040` and `C051` make of the subject's identifier.
  #
  # The 1.2 line writes both differently without changing an outcome:
  # `EEA_Country` is the same thirty-one codes as `OOTS_Country`, and `C061`'s
  # context there reaches every identifier, but `C063` has already refused every
  # scheme but `eidas`.
  EIDAS_IDENTIFIERS = {
    "#{REPRESENTATIVE}/sdg:Identifier[@schemeID='eidas']" => 'R-EDM-REQ-C061',
    "#{LEGAL_REPRESENTATIVE}/sdg:LegalPersonIdentifier" => 'R-EDM-REQ-C085',
  }.freeze

  # `R-EDM-REQ-C126`: under an `eidas` identifier, the sex is one of the three
  # values the eIDAS profile of the `Gender` list publishes.
  EIDAS_GENDERS = NaturalPerson::GENDERS

  # `R-EDM-REQ-C091` splits on this, a regular expression and not a literal:
  # `tokenize($attrval, ',\s*')`.
  PROCEDURE_SEPARATOR = /,\s*/

  # The scheme of the identifiers first: `C061`'s context is narrowed by the very
  # scheme `C063` refuses.
  def validate!
    require_eidas_schemes
    require_eidas_identifiers
    require_declared_levels_of_assurance
    require_country_codes
    require_representative_identity
    require_representative_organisation

    self
  end

  private

  def require_eidas_schemes
    EIDAS_SCHEMES.each do |path, rules|
      all(query, path).each do |identifier|
        scheme = attribute(identifier, 'schemeID')
        refuse(rules.fetch(:required), 'parsers.evidence_request.person_identifier_without_scheme') if scheme.nil?
        next if scheme == IdentifierScheme::EIDAS

        refuse(rules.fetch(:fixed), 'parsers.evidence_request.person_scheme_unexpected',
          scheme:, expected: IdentifierScheme::EIDAS)
      end
    end
  end

  # The value is read raw: the assertions normalise nothing, and their missing
  # `^` is what admits a leading blank.
  def require_eidas_identifiers
    EIDAS_IDENTIFIERS.each do |path, rule|
      all(query, path).each do |identifier|
        next if identifier.text.match?(IdentifierScheme::EIDAS_IDENTIFIER)

        refuse(rule, 'parsers.evidence_request.person_identifier_country_unknown',
          identifier: identifier.text.presence || I18n.t('parsers.evidence_request.unnamed_person_identifier'))
      end
    end
  end

  def require_declared_levels_of_assurance
    LEVELS_OF_ASSURANCE.each do |path, rules|
      all(query, path).each do |person|
        declared = text_at(person, './sdg:LevelOfAssurance')
        refuse(rules.fetch(:required), 'parsers.evidence_request.person_without_level_of_assurance') if declared.to_s.squish.empty?
        next if NaturalPerson::LEVELS_OF_ASSURANCE.include?(declared)

        refuse(rules.fetch(:listed), 'parsers.evidence_request.person_level_of_assurance_unknown',
          level: declared, admitted: NaturalPerson::LEVELS_OF_ASSURANCE.join(', '))
      end
    end
  end

  def require_country_codes
    COUNTRY_CODES.each do |path, rule|
      all(query, path).each do |code|
        next if CountryIdentificationCode.valid?(code.text)

        refuse(rule, 'parsers.evidence_request.person_country_unknown',
          country: code.text.presence || I18n.t('parsers.evidence_request.unnamed_country'))
      end
    end
  end

  def require_representative_identity
    all(query, REPRESENTATIVE).each do |person|
      require_dates_of_birth(person)
      require_genders(person)
      require_procedures(person, 'R-EDM-REQ-C081') { |value| [value] }
    end
  end

  # `R-EDM-REQ-C064`, anchored at both ends and applied to
  # `normalize-space(text())`, which `squish` is.
  def require_dates_of_birth(person)
    all(person, './sdg:DateOfBirth').each do |date|
      next if date.text.squish.match?(NaturalPerson::DATE_OF_BIRTH)

      refuse('R-EDM-REQ-C064', 'parsers.evidence_request.representative_date_of_birth_malformed',
        date: date.text.squish.presence || I18n.t('parsers.evidence_request.unnamed_date'))
    end
  end

  # `C124` judges every `sdg:Gender` against the `Gender` list whole, whatever
  # scheme the identifier names. `C126`, under `eidas`, tests `sdg:Gender=('Male',
  # 'Female','Unspecified')` on the *person*, which an absent element fails: its
  # published sentence only constrains a value, and the assertion is what plays.
  #
  # Neither exists on the 1.2 line.
  def require_genders(person)
    return unless specification.representative_gender?

    require_published_genders(person)
    require_eidas_gender(person)
  end

  def require_published_genders(person)
    all(person, './sdg:Gender').each do |gender|
      next if NaturalPerson::GENDER_CODES.include?(gender.text)

      refuse('R-EDM-REQ-C124', 'parsers.evidence_request.representative_gender_unknown',
        gender: gender.text.presence || I18n.t('parsers.evidence_request.unnamed_gender'),
        admitted: NaturalPerson::GENDER_CODES.join(', '))
    end
  end

  def require_eidas_gender(person)
    return unless at(person, "./sdg:Identifier[@schemeID='#{IdentifierScheme::EIDAS}']")
    return if all(person, './sdg:Gender').any? { |gender| EIDAS_GENDERS.include?(gender.text) }

    refuse('R-EDM-REQ-C126', 'parsers.evidence_request.representative_gender_outside_eidas',
      admitted: EIDAS_GENDERS.join(', '))
  end

  # `C084` has the organisation for context and tests
  # `not(normalize-space(sdg:LegalPersonIdentifier)='')`, so it is the absence
  # that breaks it.
  def require_representative_organisation
    all(query, LEGAL_REPRESENTATIVE).each do |organisation|
      require_legal_person_identifier(organisation)
      require_published_identifier_schemes(organisation)
      require_procedures(organisation, 'R-EDM-REQ-C091') { |value| value.split(PROCEDURE_SEPARATOR) }
    end
  end

  def require_legal_person_identifier(organisation)
    return if text_at(organisation, './sdg:LegalPersonIdentifier').to_s.squish.present?

    refuse('R-EDM-REQ-C084', 'parsers.evidence_request.representative_without_identifier')
  end

  # `C088` asserts the attribute's presence and `C089` has that attribute for
  # context, so an absent one never reaches the second.
  def require_published_identifier_schemes(organisation)
    all(organisation, './sdg:Identifier').each do |identifier|
      scheme = attribute(identifier, 'schemeID')
      refuse('R-EDM-REQ-C088', 'parsers.evidence_request.representative_identifier_without_scheme') if scheme.nil?
      next if IdentifierScheme::LEGAL_PERSON.include?(scheme)

      refuse('R-EDM-REQ-C089', 'parsers.evidence_request.representative_scheme_unpublished',
        scheme:, admitted: IdentifierScheme::LEGAL_PERSON.join(', '))
    end
  end

  # `C081` compares the value **whole** — `or` being the loosest operator of
  # XPath, its assertion reads « the value is a code, or the value is `00` » — so
  # `T1,T3` breaks it, whatever its message says. `C091` splits, on `,\s*`.
  #
  # `C091` is not executable as published: its `sch:let` binds `$attrval` to
  # *every* `sdg:AttributeValue` of the slot, and `tokenize()` takes a single
  # string. Each value is judged for itself, as the assertion does wherever it
  # runs at all.
  #
  # Neither rule filters on the URI of the attribute, though both messages name
  # `PowerOfRepresentationScope`: every sectoral attribute is judged.
  def require_procedures(person, rule)
    all(person, './sdg:SectorSpecificAttribute/sdg:AttributeValue').each do |attribute|
      unpublished = yield(attribute.text).reject { |value| ProcedureCode.admitted?(value) }
      next if unpublished.empty?

      refuse(rule, 'parsers.evidence_request.representative_procedure_unpublished',
        procedures: unpublished.join(', '))
    end
  end
end
