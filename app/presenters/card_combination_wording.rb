# What the request card says of one requirement, read from the JSON
# `GET /api/v1/resolution` answers: the card is a client of the contract alone
# (OOTS-351, decision D1), so it answers here the questions `DemoCardWording` answers for
# the demonstration from the directories themselves, and the card component
# inherited from the demonstration reads either without telling them apart.
#
# `answered` is the resolution made on the user's answers, `asked` the one made
# without them: the contract hands the questions of a type only while it is
# `classification_requise`, and a line answered keeps showing its questions.
class CardCombinationWording
  STATUSES = ResolutionAnswer::STATUSES

  NAMED = %i[requestable line_not_spoken unannounced_specification].freeze

  # One evidence type of the combination, as the resolution names it.
  class Line
    def initialize(entry, asked_entry, answers)
      @entry = entry
      @asked_entry = asked_entry || {}
      @answers = answers || {}
    end

    def evidence_type_id = entry['id']

    def evidence_type_uuid = EvidenceType.new(id: evidence_type_id).uuid

    def evidence_type = entry['intitule'].presence

    def evidence_type_language = (entry['langue'] if evidence_type)

    def provider = entry.dig('fournisseur', 'nom').presence

    def provider_language = (entry.dig('fournisseur', 'langue') if provider)

    def status = entry['statut']

    # Named, and so offered — `ligne_non_parlee` and `specification_non_annoncee`
    # name a provider the card then says it cannot ask.
    def nameable?
      provider.present? && evidence_type.present? && STATUSES.values_at(*NAMED).include?(status)
    end

    def unspoken? = STATUSES.values_at(:line_not_spoken, :unannounced_specification).include?(status)

    def published_nothing? = status == STATUSES[:no_provider]

    def questions = Array(asked_entry['questions']).grep(Hash)

    def asking? = questions.any?

    # The answers to these questions and to no others.
    def provider_classifications = answers.slice(*questions.pluck('id'))

    def answered? = asking? && provider_classifications.size == questions.size

    private

    attr_reader :entry, :asked_entry, :answers
  end

  attr_reader :country_code

  # `refused_status`: the HTTP status the resolution answered when it refused.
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
      requirements = Array(answered['exigences']).grep(Hash)
      requirements.find { |entry| entry['id'] == @requirement_id } || requirements.first
    end
  end

  def requirement_id = requirement_entry&.dig('id') || @requirement_id

  def requirement_uuid = requirement_id.to_s.split('/').last

  # The English wording the Evidence Broker publishes first, whatever the
  # language of the card (OOTS-351, decision « La carte »): the portal passes no label.
  def requirement = chosen_wording&.last.presence

  def requirement_language = (chosen_wording&.first&.upcase if requirement)

  def combinations = Array(requirement_entry&.dig('combinaisons')).grep(Hash)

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

  # Nothing published for the requirement, as opposed to directories that would
  # not answer.
  def published_nothing? = refused_status.nil? && (requirement_entry.nil? || combinations.empty?)

  # The combinations as a list offers them, `[label, identifier, { lang: }]`.
  def combination_options
    combinations.map { |entry| [label(entry), entry['id'], { lang: label_language(entry) }] }
  end

  private

  attr_reader :answered, :asked, :answers, :refused_status

  def chosen_wording
    wordings = requirement_entry&.dig('intitules')
    return if wordings.blank?

    wordings.find { |language, _| language.to_s.casecmp?('EN') } || wordings.first
  end

  def asked_type(type_id)
    Array(asked['exigences']).grep(Hash).flat_map { Array(it['combinaisons']) }
      .flat_map { Array(it['types']) }.find { |entry| entry['id'] == type_id }
  end

  def label(entry)
    types = Array(entry['types'])
    names = types.map { it['intitule'].presence || it['id'] }
    return names.first if names.one?

    I18n.t('presenters.demo_card_wording.and', first: names[..-2].join(I18n.t('presenters.demo_card_wording.separator')),
      last: names.last)
  end

  def label_language(entry)
    languages = Array(entry['types']).pluck('langue').uniq
    languages.first if languages.one?
  end
end
