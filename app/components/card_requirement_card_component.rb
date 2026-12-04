# The request card a service provider places in its portal's page: the card of
# the demonstration procedure, rendered by its own template (decision « La
# carte »), whose addresses are the card's and whose forms carry what the card
# holds no session for (`CardParameters`).
class CardRequirementCardComponent < DemoRequirementCardComponent
  # `carried` is the `CardParameters` of the request being answered.
  def initialize(carried:, **)
    @carried = carried
    super(**)
  end

  def zone_path = helpers.card_state_path

  def country_path = helpers.card_country_path

  def combination_path = helpers.card_evidence_type_list_path

  def answer_path(_line) = helpers.card_provider_classification_path

  def reload_path = helpers.card_path(carried.base)

  # Every line's answers under its own type: the card resolves them all at once
  # (`card_card_controller.js` sends the questions of every line).
  def question_name(line, question) = "reponses[#{line.evidence_type_id}][#{question.id}]"

  # The country list carries what every request does; the combination list the
  # country too; the questions the combination too. What a list changes is not
  # carried: choosing a country undoes the combination, and either undoes the
  # answers.
  def carried_fields(list)
    fields = list == :country ? carried.base : carried.carried
    safe_join(fields.map { |name, value| hidden_field_tag(name, value, id: nil) })
  end

  # `indisponible` where nothing can be asked and nothing waits on the user:
  # the portal's own field comes back below the card (RG42).
  def root_data = { card_issue: issue }.compact

  def issue
    'indisponible' unless askable? || unchosen? || lines.any? { |line| line.asking? && !line.answered? }
  end

  private

  attr_reader :carried
end
