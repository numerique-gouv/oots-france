# `answered` is the resolution made on the user's answers, `asked` the one made
# without them: the contract hands the questions of a type only while it is
# `classification_required`, and a line answered keeps showing its questions.
class CardCombinationWording
  UNSPOKEN = %w[line_not_spoken unannounced_specification].freeze
  NAMED = ['requestable', *UNSPOKEN].freeze

  class Line
    def initialize(entry, asked_entry, answers)
      @entry = entry
      @asked_entry = asked_entry || {}
      @answers = answers || {}
    end

    def evidence_type_id = entry['id']

    def evidence_type_uuid = EvidenceType.new(id: evidence_type_id).uuid

    def evidence_type = entry['label'].presence

    def evidence_type_language = (entry['language'] if evidence_type)

    def provider = entry.dig('provider', 'name').presence

    def provider_language = (entry.dig('provider', 'language') if provider)

    def status = entry['status']

    # `line_not_spoken` and `unannounced_specification` name a provider the card
    # then says it cannot ask.
    def nameable?
      provider.present? && evidence_type.present? && NAMED.include?(status)
    end

    def unspoken? = UNSPOKEN.include?(status)

    def published_nothing? = status == 'no_provider'

    def questions = Array(asked_entry['questions']).grep(Hash)

    def asking? = questions.any?

    def provider_classifications = answers.slice(*questions.pluck('id'))

    def answered? = asking? && provider_classifications.size == questions.size

    private

    attr_reader :entry, :asked_entry, :answers
  end

  attr_reader :country_code

  def initialize(answered:, asked:, country_code:, requirement_id: nil, combination_id: nil, answers: {},
                 refused_status: nil)
    @answered = answered || {}
    @asked = asked || @answered
    @country_code = country_code
    @requirement_id = requirement_id
    @chosen_combination_id = combination_id
    @answers = answers
    @refused_status = refused_status
  end

  # The resolution refused outright, otherwise than because the directories
  # would not answer: the card has nothing to offer, and says OOTS unavailable.
  def unavailable? = refused_status.present? && refused_status != 502

  def requirement_entry
    @requirement_entry ||= begin
      requirements = Array(answered['requirements']).grep(Hash)
      requirements.find { |entry| entry['id'] == @requirement_id } || requirements.first
    end
  end

  def requirement_id = requirement_entry&.dig('id') || @requirement_id

  def requirement_uuid = requirement_id.to_s.split('/').last

  # English whatever the language of the card (OOTS-351, decision « La carte »):
  # the portal passes no label.
  def requirement = chosen_wording&.last.presence

  def requirement_language = (chosen_wording&.first&.upcase if requirement)

  def combinations = Array(requirement_entry&.dig('evidenceTypeLists')).grep(Hash)

  def choosable? = combinations.many?

  def combination
    return combinations.first if combinations.one?

    combinations.find { |entry| entry['id'] == @chosen_combination_id }
  end

  def combination_id = combination&.dig('id')

  def lines
    @lines ||= Array(combination&.dig('types')).grep(Hash).map do |entry|
      Line.new(entry, asked_type(entry['id']), answers[entry['id']])
    end
  end

  def nameable? = lines.any? && lines.all?(&:nameable?)

  def published_nothing? = refused_status.nil? && (requirement_entry.nil? || combinations.empty?)

  def combination_options
    combinations.map { |entry| [label(entry), entry['id'], { lang: label_language(entry) }] }
  end

  private

  attr_reader :answered, :asked, :answers, :refused_status

  def chosen_wording
    wordings = requirement_entry&.dig('descriptions')
    return if wordings.blank?

    wordings.find { |language, _| language.to_s.casecmp?('EN') } || wordings.first
  end

  def asked_type(type_id)
    Array(asked['requirements']).grep(Hash).flat_map { Array(it['evidenceTypeLists']) }
      .flat_map { Array(it['types']) }.find { |entry| entry['id'] == type_id }
  end

  def label(entry)
    types = Array(entry['types'])
    names = types.map { it['label'].presence || it['id'] }
    return names.first if names.one?

    I18n.t('presenters.card_combination_wording.and', first: names[..-2].join(I18n.t('presenters.card_combination_wording.separator')),
      last: names.last)
  end

  def label_language(entry)
    languages = Array(entry['types']).pluck('language').uniq
    languages.first if languages.one?
  end
end
