# The request card and its zone, built the same way whichever of its addresses
# draws them: what the card offers must not depend on which request answered.
#
# Everything comes from the contract (decision D1): the resolution for what the
# card names, the state of each exchange under the call token the portal sealed
# for it, and the card's own memory, read only once the contract has accepted
# that token (RG44).
module BuildsRequestCards
  extend ActiveSupport::Concern

  # One exchange the card follows: the token it was read under, what the card
  # says of it, and the memory the card kept of it, if any.
  Followed = Data.define(:exchange_id, :wording, :request)

  OFFERED_COUNTRIES = HoldsDemoCountries::OFFERED

  private

  # The resolution on the user's answers and, where there are some, the one
  # without them, which alone still names the questions they answered.
  def resolved_wording(country_code:, requirement_id:, combination_id: nil, answers: {})
    answered = resolve(country_code, requirement_id, answers)
    return refused_wording(answered.status, country_code, requirement_id) unless answered.readable?

    asked = answers.present? ? resolve(country_code, requirement_id, {}) : answered
    CardCombinationWording.new(answered: answered.payload, asked: (asked.payload if asked.readable?), country_code:,
      requirement_id:, combination_id:, answers:)
  rescue DemoContractError => e
    Rails.logger.warn(LogLine.t('controllers.builds_request_cards.unresolved', error: e.message))
    refused_wording(Demo::ContractAnswer::UNREACHED, country_code, requirement_id)
  end

  # Resolved on what `chosen` — a `CardParameters` — says the user chose.
  def wording_for(chosen)
    resolved_wording(country_code: chosen.country_code, requirement_id: chosen.requirement_id,
      combination_id: chosen.combination_id, answers: chosen.answers)
  end

  # In the country, on the combination and the answers the memory keeps of the
  # latest exchange followed, and held there while one of them is under way or
  # delivered. Exchanges the memory no longer keeps are said by their status.
  def resumed_card(followed)
    latest = followed.filter_map(&:request).max_by(&:created_at)
    resumed = latest ? carried_from(followed, latest) : carried
    wording = wording_for(resumed)
    return if wording.unavailable?

    zone = latest ? offered_zone(wording, carried: resumed, followed:) : status_zone(followed, carried:)
    card_component(wording, carried: resumed, zone:, held: held?(followed))
  end

  def resolve(country_code, requirement_id, answers)
    resolution_client.fetch(procedure_code: carried.procedure_code, country_code:, requirement_id:, answers:)
  end

  def refused_wording(status, country_code, requirement_id)
    CardCombinationWording.new(answered: {}, asked: {}, country_code:, requirement_id:, refused_status: status)
  end

  # `held`: a request of the card is under way or delivered, and the card stays
  # in its country and on its combination, as the demonstration's does.
  def card_component(wording, carried:, zone: nil, held: false)
    CardRequirementCardComponent.new(
      carried:, wording:, country_code: wording.country_code, country_name: country_names[wording.country_code],
      countries: (country_options unless held),
      combinations: (wording.combination_options if wording.choosable? && !held),
      zone:, unspoken: unspoken(wording), questions: (held ? {} : questions(wording)),
    )
  end

  # The zone of a card whose every line names its provider, on the exchanges
  # it follows.
  def offered_zone(wording, carried:, followed: [], failures: {})
    return unless wording.nameable? && unspoken(wording).empty?

    card_zone(named(wording, carried), latest_by_type(followed), carried:, failures:)
  end

  # What the button carries of what the card showed, and what the memory keeps
  # of the combination: the requirement and each type with its provider.
  def named(wording, carried)
    {
      'exigence' => wording.requirement_id, 'intitule' => wording.requirement,
      'langue' => wording.requirement_language, 'combinaison' => wording.combination_id || carried.combination_id,
      'types' => wording.lines.map do |line|
        { 'id' => line.evidence_type_id, 'intitule' => line.evidence_type, 'langue' => line.evidence_type_language,
          'fournisseur' => line.provider, 'fournisseurLangue' => line.provider_language }
      end,
    }
  end

  # One block per type of the combination, in its order: every block after the
  # first whose document is not in hand is queued (RG22), as in
  # `ReadsDemoRequest#demo_request_zone`.
  def card_zone(named, followed_by_type, carried:, failures: {})
    waiting = false
    types = Array(named['types'])
    blocks = types.each_with_index.map do |type, index|
      block = card_block(type, followed_by_type[type['id']], named:, carried:, position: index + 1, count: types.size,
        queued: waiting, failures:)
      waiting ||= !block.delivered?
      block
    end

    DemoRequestZoneComponent.new(requirement_uuid: requirement_uuid_of(named), blocks:)
  end

  def card_block(type, followed, named:, carried:, position:, count:, queued:, failures:)
    evidence_type = DemoRequestZoneComponent::Type.new(uuid: EvidenceType.new(id: type['id']).uuid,
      name: type['intitule'], language: type['langue'])

    CardRequestComponent.new(carried:, lines: named, exchange_id: followed&.exchange_id, outcome: followed&.wording,
      requirement_uuid: requirement_uuid_of(named), evidence_type:, position:, count:, queued:,
      failure: failures[evidence_type.uuid])
  end

  # Exchanges the memory no longer keeps: their status, and nothing of what
  # was asked (RG45).
  def status_zone(followed, carried:)
    blocks = followed.each_with_index.map do |each, index|
      CardRequestComponent.new(carried:, exchange_id: each.exchange_id, outcome: each.wording, requirement_uuid: '',
        evidence_type: DemoRequestZoneComponent::Type.new(uuid: each.exchange_id, name: nil, language: nil),
        position: index + 1, count: followed.size)
    end

    DemoRequestZoneComponent.new(requirement_uuid: '', blocks:)
  end

  # The zone of the exchanges followed, from what the memory keeps of the
  # latest: its combination, its country, its answers.
  def followed_zone(followed, failures: {})
    latest = followed.filter_map(&:request).max_by(&:created_at)
    return status_zone(followed, carried:) if latest.nil?

    card_zone(latest.combination, latest_by_type(followed), carried: carried_from(followed, latest), failures:)
  end

  def latest_by_type(followed)
    followed.select(&:request).group_by { |each| each.request.evidence_type_id }
      .transform_values { |list| list.max_by { |each| each.request.created_at } }
  end

  def carried_from(followed, latest)
    answers = followed.filter_map(&:request).select { |request| request.evidence_type_list_id == latest.evidence_type_list_id }
      .to_h { |request| [request.evidence_type_id, request.provider_classifications] }.compact_blank

    carried.with(pays: latest.country_code, combinaison: latest.evidence_type_list_id, reponses: answers,
      exigence: latest.requirement_id)
  end

  def requirement_uuid_of(named) = named['exigence'].to_s.split('/').last.to_s

  def held?(followed) = followed.any? { |each| each.wording.holds_country? }

  # Every exchange the frame sent a call token for, in the order it sent them.
  def followed_exchanges
    @followed_exchanges ||= call_tokens.map { |exchange_id, token| follow(exchange_id, token) }
  end

  def call_tokens
    tokens = params[:jetons]
    return {} unless tokens.respond_to?(:to_unsafe_h)

    tokens.to_unsafe_h.select { |exchange_id, token| exchange_id.present? && token.is_a?(String) && token.present? }
  end

  # Read under the token the portal sealed for this exchange, and under none
  # that does not name it (RG7): the memory is read only once the contract
  # has accepted it.
  def follow(exchange_id, token, unconfirmed: nil)
    blank = Card::Request.new(exchange_id:)
    return Followed.new(exchange_id:, wording: unreadable(blank), request: nil) unless claims?(token, exchange_id)

    read(exchange_id, token, blank, unconfirmed)
  rescue DemoContractError => e
    Rails.logger.warn(LogLine.t('controllers.reads_demo_request.unanswered', error: e.message))
    Followed.new(exchange_id:, wording: CardOutcomeWording.unanswered(request: blank, error: e.message), request: nil)
  end

  def read(exchange_id, token, blank, unconfirmed)
    state = state_client.fetch(exchange_id, token:)
    request = (Card::Request.find_by(exchange_id:) if state.readable?)

    Followed.new(exchange_id:, request:,
      wording: CardOutcomeWording.new(answer: state, request: request || blank, unconfirmed:))
  end

  def unreadable(request) = CardOutcomeWording.new(answer: Demo::ContractAnswer.new(status: 401), request:)

  # The claim is read once the signature is the contract's to check: the card
  # holds no key, and presents only a token that names the exchange it reads.
  def claims?(token, exchange_id)
    payload, = JWT.decode(token, nil, false)
    payload.is_a?(Hash) && payload['echange'] == exchange_id
  rescue JWT::DecodeError
    false
  end

  def unspoken(wording)
    wording.lines.select(&:unspoken?).to_h { |line| [line.evidence_type_uuid, EdmSpecification.preferred] }
  end

  # Chapter 3.1.4 §4.4.3.3: « codelist, string or boolean and Evidence
  # Requesters MUST support all three of these ».
  def questions(wording)
    wording.lines.select(&:asking?).to_h do |line|
      [line.evidence_type_uuid, line.questions.map { |entry| question(entry, line.provider_classifications) }]
    end
  end

  def question(entry, answers)
    language, label = chosen_text(entry['libelles'])
    options = Array(entry['valeurs']).grep(Hash).map { |value| [value['libelle'].presence || value['code'], value['code']] }

    DemoRequirementCardComponent::Question.new(id: entry['id'], control: control(entry, options), label:, language:,
      options:, value: answers[entry['id']])
  end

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

  def country_options
    @country_options ||= OFFERED_COUNTRIES
      .map { |code| [CountryTagComponent.label(code, country_names[code]), code] }
      .sort_by { |(_, code)| country_names[code].presence || code }
  end

  def offered_country?(code) = OFFERED_COUNTRIES.include?(code)

  def country_names = @country_names ||= CodeListClient.new.country_names(lang: I18n.locale)

  def resolution_client = @resolution_client ||= Card::ResolutionClient.new

  def state_client = @state_client ||= Card::ExchangeStateClient.new
end
