# The questions the Data Service Directory asks on each line of the request
# card, by evidence type UUID, each in the control the card's template draws
# for its type and on the answer already given — as the resolution of the
# contract hands them.
class CardQuestions
  def initialize(wording)
    @wording = wording
  end

  def by_line
    wording.lines.select(&:asking?).to_h do |line|
      [line.evidence_type_uuid, line.questions.map { |entry| question(entry, line.provider_classifications) }]
    end
  end

  private

  attr_reader :wording

  def question(entry, answers)
    language, label = chosen_text(entry['descriptions'])
    options = Array(entry['values']).grep(Hash).map { |value| [value['label'].presence || value['code'], value['code']] }

    CardRequirementCardComponent::Question.new(id: entry['id'], control: control(entry, options), label:, language:,
      options:, value: answers[entry['id']])
  end

  # Chapter 3.1.4 §4.4.3.3: « codelist, string or boolean and Evidence
  # Requesters MUST support all three of these ».
  def control(entry, options)
    if entry['type'] == EvidenceProviderClassification::BOOLEAN then :radio
    elsif options.any? then :select
    else :text
    end
  end

  # The language of the card, English failing it, the first failing both.
  def chosen_text(texts)
    texts = texts.to_h
    [I18n.locale.to_s, 'EN'].lazy.filter_map { |wanted| texts.find { |language, _| language.casecmp?(wanted) } }.first ||
      texts.first
  end
end
