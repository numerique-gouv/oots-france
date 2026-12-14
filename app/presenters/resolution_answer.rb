# What a French procedure portal reads of the directories before any request,
# as the JSON `GET /api/v1/resolution` answers: each requirement of the
# procedure with the combinations the country publishes for it, and for each
# evidence type its provider and formats, or the questions the Data Service
# Directory asks first.
#
# The wording of a requirement and of a question travels in every language the
# directories publish it in, keyed by the language as they write it, for the
# portal to choose; the name of a type and of a provider travels in one, with
# that language beside it.
class ResolutionAnswer
  STATUSES = {
    requestable: 'demandable',
    line_not_spoken: 'ligne_non_parlee',
    unannounced_specification: 'specification_non_annoncee',
    classification_required: 'classification_requise',
    no_provider: 'aucun_fournisseur',
    directory_unanswered: 'annuaire_sans_reponse',
  }.freeze

  def initialize(procedure_code:, country_code:, requirements:, combinations:, outcomes:)
    @procedure_code = procedure_code
    @country_code = country_code
    @requirements = requirements
    @combinations = combinations
    @outcomes = outcomes
  end

  def to_h
    {
      codeDemarche: @procedure_code,
      codePays: @country_code,
      exigences: @requirements.map { |requirement| requirement_entry(requirement) },
    }
  end

  private

  def requirement_entry(requirement)
    {
      id: requirement.id,
      intitules: requirement.descriptions,
      combinaisons: @combinations.fetch(requirement.id).map { |list| combination_entry(list) },
    }
  end

  def combination_entry(list) = { id: list.id, types: list.evidence_types.map { |type| type_entry(type) } }

  def type_entry(type)
    outcome = @outcomes.fetch(type.id)

    {
      id: type.id, intitule: type.label, langue: type.label_language,
      statut: STATUSES.fetch(outcome.status),
      **provider_entry(outcome),
      **questions_entry(outcome),
    }
  end

  # Named by `sdg:Publisher`, the organisation, rather than by the access
  # service it publishes through: chapter 1 §2, requirement 27, has the user
  # confirm « the name of evidence provider ».
  def provider_entry(outcome)
    provider = outcome.provider
    return {} if provider.nil?

    entry = { fournisseur: { nom: provider.label, langue: provider.label_language }, formats: outcome.formats }
    entry[:lignesAnnoncees] = provider.access_point.conforms_to if outcome.line_not_spoken? || outcome.unannounced_specification?
    entry
  end

  def questions_entry(outcome)
    return {} unless outcome.classification_required?

    { questions: outcome.questions.map { |question| question_entry(question, outcome.values) } }
  end

  # Chapter 3.1.4 §4.4.3.3: a question is a `codelist`, a `string` or a
  # `boolean`, and the portal answers it under its identifier.
  def question_entry(question, values)
    entry = { id: question.id, libelles: question.descriptions, type: question.type }
    entry[:valeurs] = code_list(values[question.id]) if question.code_list?
    entry
  end

  def code_list(values) = values&.map { |name, code| { code:, libelle: name } }
end
