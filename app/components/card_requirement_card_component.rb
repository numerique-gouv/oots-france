# The request card a service provider places in its portal's page: one
# requirement of the procedure, the combination of evidence types that
# satisfies it, the provider holding each of them, and the button that asks for
# them. Its forms carry what the card holds no session for (`CardParameters`).
#
# The two names are what requirement 27 of chapter 1 §2 asks for word for word —
# « The user is provided with information about name of evidence provider and
# evidence type for confirmation, before any request is made » — so a card
# unable to name them for every type of its combination offers nothing to
# click: the requirement is a condition of the request, not a decoration on it.
#
# `zone` is where the buttons live, and it is the one part of the card an
# answer replaces: the card itself says what the requirement is and who
# satisfies it, which no answer changes. Every card that can name its two names
# for every line carries one, and each follows its own requests — chapter 4.4
# §4.2.2 has « different basic flows … executed sequentially and/or in
# parallel », so no card waits on its neighbour. The address the browser
# re-asks is what tells them apart: it names this card's requirement.
#
# `countries` is the member states the user may pick the evidence to come from —
# step 16 of chapter 1 §10.1 — as `[label, code]` pairs; `nil` where the card
# stays in the country of the request it follows, which it then only names.
#
# `combinations` is the combinations the country publishes for the requirement,
# where it publishes several — chapter 3.2.2 §2.3 has the user select one — as
# `[label, identifier, { lang: }]`; `nil` where there is nothing to choose, or
# where the card names the combination of the request it follows.
#
# `unspoken` is the version of the EDM the journey plays, by evidence type UUID,
# where the provider's gateway announces others and not it: the card's line for
# that type says so, and the card offers no button.
#
# `questions` is what the Data Service Directory asks before it can name the
# provider of a line — `DSD:ERR:0005`, chapter 3.1.4 §4.4.3.3 — by evidence
# type UUID, each a `Question` in the control its type calls for, on the answer
# the line was resolved on; nothing for a line asking nothing, and for every
# line of a card that follows a request.
#
# `carried` is the `CardParameters` of the request being answered.
class CardRequirementCardComponent < ViewComponent::Base
  # One question of the Data Service Directory as the card asks it: `control` is
  # `:select` for a `codelist` whose values could be read — `options` being
  # `[[name, code], …]` —, `:radio` for a `boolean`, `:text` for a `string` and
  # for a `codelist` whose list could not. `label` is the question as the
  # directory words it, in `language`.
  Question = Data.define(:id, :control, :label, :language, :options, :value)

  def initialize(carried:, wording:, country_code:, country_name: nil, zone: nil, countries: nil, combinations: nil,
                 unspoken: {}, questions: {})
    @carried = carried
    @wording = wording
    @questions = questions
    @combinations = combinations
    @country_code = country_code
    @country_name = country_name
    @zone = zone
    @countries = countries
    @unspoken = unspoken
    super()
  end

  attr_reader :zone, :countries, :combinations, :country_code

  def questions(line) = @questions[line.evidence_type_uuid]

  def unspoken(line) = @unspoken[line.evidence_type_uuid]

  # The jurisdiction the evidence was sought in, which the card names twice: in
  # what satisfies the requirement, and in what stands there when nothing does.
  # A box of its own each time — a ViewComponent instance is single-use.
  def country_tag = CountryTagComponent.new(code: @country_code, name: @country_name)

  # The name alone, where the line above already shows the country in its box:
  # a second flag and a second code would say the same thing twice.
  def country_name = @country_name.presence || @country_code

  CLASSES = %w[fr-card fr-card--shadow fr-card--no-arrow requirement-card fr-col-12 fr-col-md-8 fr-mb-4w].freeze

  # A requirement nothing satisfies is a dead end of the procedure, and the card
  # says so by its ground as well as by its wording — never by the ground alone,
  # which RGAA 3.1 forbids. A country publishing several combinations is no dead
  # end, whatever the one chosen answers: the others remain. Nor is a line the
  # Data Service Directory asks a question on, which another answer may
  # resolve; one it names no provider for leaves the combination unsatisfiable
  # (chapter 3.2.4 §4.3.2: « satisfied, if and only if, for all included
  # Evidence Types »).
  def css_classes = class_names(*CLASSES, 'requirement-card--unsatisfiable' => unsatisfiable?)

  def unsatisfiable?
    !choosable? && (lines.empty? || lines.any? { |line| !line.nameable? && !line.asking? })
  end

  # What a line says under its questions: the provider the answers designate,
  # or the refusal the answers met — and nothing while the questions wait for
  # their first answers, nothing being refused yet.
  def refused?(line) = !line.nameable? && (!line.asking? || line.answered?)

  # Several combinations, and none chosen yet: the foot names nothing and
  # offers nothing, the list above waiting for the user.
  def unchosen? = choosable? && combination_id.nil?

  # Nothing to name for any type: the resolution stopped before the types, and
  # the card says why in its foot.
  def refused_whole? = lines.empty? && !unchosen?

  # A country publishing nothing for the type, or a directory that declined to
  # answer for it: `wording` is a line, or the card when no line was reached.
  def refusal(wording)
    if wording.published_nothing?
      t('components.card_requirement_card.no_provider_html', country: country_name)
    else
      t('components.card_requirement_card.no_answer_html', country: country_name)
    end
  end

  # The requirement names the card whatever the directories answered next:
  # one nobody serves is still one the procedure rests on.
  def titled? = requirement.present?

  def askable? = nameable? && zone.present?

  def question_field(line, question) = "question-#{requirement_uuid}-#{line.evidence_type_uuid}-#{question.id}"

  # Every line's answers under its own type: the card resolves them all at once
  # (`card_card_controller.js` sends the questions of every line).
  def question_name(line, question) = "answers[#{line.evidence_type_id}][#{question.id}]"

  def answer_failure_field(line) = "reponse-#{requirement_uuid}-#{line.evidence_type_uuid}-erreur"

  def zone_path = helpers.card_state_path

  def country_path = helpers.card_country_path

  def combination_path = helpers.card_evidence_type_list_path

  def answer_path = helpers.card_provider_classification_path

  def reload_path = helpers.card_path(carried.base)

  # What a form of the card carries beside its own field, `list` saying which
  # form. The country list carries what every request does, and leaves out the
  # country and the combination, which choosing a country resets; the
  # combination list and the questions carry them too.
  def carried_fields(list)
    fields = list == :country ? carried.base : carried.carried
    safe_join(fields.map { |name, value| hidden_field_tag(name, value, id: nil) })
  end

  # `unavailable` where nothing can be asked and nothing waits on the user:
  # the portal's own field comes back below the card (OOTS-351 RG42).
  def root_data = { card_reason: ('nothing_to_ask' if issue), card_issue: issue }.compact

  def issue
    CardOutcomeWording::UNAVAILABLE unless askable? || unchosen? || lines.any? { |line| line.asking? && !line.answered? }
  end

  # The card's own address in the page, which a reload of the page can land on.
  def anchor = self.class.anchor(requirement_uuid)

  # What the page is scrolled to when the user comes back from a preview space
  # to the card the request was made from.
  def self.anchor(requirement_uuid) = "exigence-#{requirement_uuid}"

  def country_field = "pays-#{requirement_uuid}"

  def failure_field = "#{country_field}-erreur"

  def combination_field = "combinaison-#{requirement_uuid}"

  def combination_failure_field = "#{combination_field}-erreur"

  delegate :nameable?, :choosable?, :lines, :combination_id, :published_nothing?, :requirement, :requirement_language,
    :requirement_uuid, to: :wording

  private

  attr_reader :wording, :carried
end
