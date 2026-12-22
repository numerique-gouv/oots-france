# The request card and its zone, built the same way whichever of its addresses
# draws them: what the card offers must not depend on which request answered.
#
# Everything comes from the contract (OOTS-351, decision D1): the resolution for what the
# card names, the state of each exchange under the call token the portal sealed
# for it, and the card's own memory, read only once the contract has accepted
# that token (OOTS-351 RG44).
module BuildsRequestCards
  extend ActiveSupport::Concern

  # One exchange the card follows: the state the contract answered, what the
  # card says of it, and the memory the card kept of it, if any.
  Followed = Data.define(:exchange_id, :answer, :wording, :request)

  # As many as a card follows at most — one per document of a combination —, so
  # that one request asks the contract no more than that.
  FOLLOWED_AT_MOST = 10

  # How long one request of the card spends reading states before it starts no
  # other reading: opening a call token may wait twenty seconds on its
  # requester's keys, and the browser gives up after thirty (OOTS-426 RG16).
  READING_BUDGET = 15.seconds

  # The `OOTS_Country` code list, which chapter 3.2.4 §4.3 names as the source
  # of the optional parameters, without `EU`: not a state a user designates.
  OFFERED_COUNTRIES = (IdentifierScheme::OOTS_COUNTRIES - ['EU']).freeze

  private

  # The resolution on the user's answers and, where there are some, the one
  # without them, which alone still names the questions they answered.
  def resolved_wording(country_code:, requirement_id:, combination_id:, answers:)
    answered = resolve(country_code, requirement_id, answers)
    return refused_wording(answered, country_code, requirement_id) unless answered.readable?

    asked = answers.present? ? resolve(country_code, requirement_id, {}) : answered
    return refused_wording(asked, country_code, requirement_id) unless asked.readable?

    CardCombinationWording.new(answered: answered.payload, asked: asked.payload, country_code:, requirement_id:,
      combination_id:, answers:)
  rescue DemoContractError => e
    refused_wording(Demo::ContractAnswer.unreached(error: e.message), country_code, requirement_id)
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

    zone = offered_zone(wording, carried: resumed, followed:)
    card_component(wording, carried: resumed, zone:, held: held?(followed))
  end

  def resolve(country_code, requirement_id, answers)
    requester_contract.resolve(procedure_code: carried.procedure_code, country_code:, requirement_id:, answers:,
      specification: carried.specification, outside_procedure: carried.outside_procedure?)
  end

  # Logged as much as said: the card says only that OOTS is unavailable, or
  # that the country could not answer, and the log keeps what the contract said.
  def refused_wording(answer, country_code, requirement_id)
    Rails.logger.warn(LogLine.t('controllers.builds_request_cards.unresolved',
      country: country_code, status: answer.status, error: answer.error))

    CardCombinationWording.new(answered: {}, asked: {}, country_code:, requirement_id:, refused_status: answer.status)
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
  def offered_zone(wording, carried:, followed: [])
    return status_zone(followed, carried:) unless remembered?(followed)
    return unless wording.nameable? && unspoken(wording).empty?

    card_zone(named(wording, carried), followed, carried:)
  end

  # What the button carries of what the card showed, and what the memory keeps
  # of the combination: the requirement and each type with its provider.
  def named(wording, carried)
    {
      'requirement' => wording.requirement_id, 'label' => wording.requirement,
      'language' => wording.requirement_language, 'evidence_type_list' => wording.combination_id || carried.combination_id,
      'types' => wording.lines.map do |line|
        { 'id' => line.evidence_type_id, 'label' => line.evidence_type, 'language' => line.evidence_type_language,
          'provider' => line.provider, 'provider_language' => line.provider_language }
      end,
    }
  end

  # One block per type of the combination, in its order: every block after the
  # first whose document is not in hand is queued (OOTS-351 RG22).
  # Every zone of the card passes here, on every exchange it follows, so that
  # the one rule of `remembered?` holds whichever address draws it.
  def card_zone(named, followed, carried:, failures: {})
    return status_zone(followed, carried:) unless remembered?(followed)

    followed_by_type = latest_by_type(followed)
    blocks = zone_blocks(named, followed_by_type, carried: following(carried, followed_by_type.values), failures:)
    CardRequestZoneComponent.new(requirement_uuid: requirement_uuid_of(named), blocks:)
  end

  def zone_blocks(named, followed_by_type, carried:, failures:)
    types = named_types(named)
    waiting = false
    types.each_with_index.map do |type, index|
      block = card_block(type, followed_by_type[type['id']], named:, carried:, position: index + 1, count: types.size,
        queued: waiting, failures:)
      waiting ||= !block.delivered?
      block
    end
  end

  def card_block(type, followed, named:, carried:, position:, count:, queued:, failures:)
    evidence_type = CardRequestZoneComponent::Type.new(uuid: EvidenceType.new(id: type['id']).uuid,
      name: type['label'], language: type['language'])

    CardRequestComponent.new(carried:, lines: named, exchange_id: followed&.exchange_id, outcome: followed&.wording,
      requirement_uuid: requirement_uuid_of(named), evidence_type:, position:, count:, queued:,
      failure: failures[evidence_type.uuid])
  end

  # Exchanges the memory no longer keeps: their status, and nothing of what
  # was asked (OOTS-351 RG45).
  def status_zone(followed, carried:)
    carried = following(carried, followed)
    blocks = followed.each_with_index.map do |each, index|
      CardRequestComponent.new(carried:, exchange_id: each.exchange_id, outcome: each.wording, requirement_uuid: '',
        offered: false,
        evidence_type: CardRequestZoneComponent::Type.new(uuid: each.exchange_id, name: nil, language: nil),
        position: index + 1, count: followed.size)
    end

    CardRequestZoneComponent.new(requirement_uuid: '', blocks:)
  end

  # The zone of the exchanges followed, from what the memory keeps of the
  # latest: its combination, its country, its answers.
  def followed_zone(followed)
    latest = followed.filter_map(&:request).max_by(&:created_at)
    return status_zone(followed, carried:) unless latest && remembered?(followed)

    card_zone(latest.combination, followed, carried: carried_from(followed, latest))
  end

  def named_types(named) = Array(named['types']).grep(Hash).select { |type| type['id'].is_a?(String) }

  # What a zone carries of the exchanges it follows, which its reload resumes on.
  def following(carried, followed) = carried.with(exchange: followed.map(&:exchange_id).join(' '))

  # Every exchange followed — none at all, or each with its memory and a state
  # read: one the card cannot place leaves the zone said by status, a block of
  # its type would otherwise offer to ask again for a document already asked
  # for (chapter 4.4 §4.1: asking again is a new exchange).
  def remembered?(followed) = followed.all?(&:request)

  def latest_by_type(followed)
    followed.select(&:request).group_by { |each| each.request.evidence_type_id }
      .transform_values { |list| list.max_by { |each| each.request.created_at } }
  end

  def carried_from(followed, latest)
    answers = followed.filter_map(&:request).select { |request| request.evidence_type_list_id == latest.evidence_type_list_id }
      .to_h { |request| [request.evidence_type_id, request.provider_classifications] }.compact_blank

    carried.with(country: latest.country_code, evidence_type_list: latest.evidence_type_list_id, answers:,
      requirement: latest.requirement_id)
  end

  def requirement_uuid_of(named) = named['requirement'].to_s.split('/').last.to_s

  def held?(followed) = followed.any? { |each| each.wording.holds_country? }

  # Every exchange the frame sent a call token for, in the order it sent them.
  def followed_exchanges
    @followed_exchanges ||= call_tokens.map { |exchange_id, token| follow(exchange_id, token) }
  end

  def call_tokens
    tokens = params[:tokens]
    return {} unless tokens.respond_to?(:to_unsafe_h)

    tokens.to_unsafe_h.select { |exchange_id, token| exchange_id.match?(Card::Request::EXCHANGE_ID) && token.is_a?(String) }
      .first(FOLLOWED_AT_MOST).to_h
  end

  # Read under the token the portal sealed for this exchange, and under none
  # that does not name it (OOTS-351 RG7): the memory is read only once the contract
  # has accepted it.
  def follow(exchange_id, token, unconfirmed: nil)
    blank = Card::Request.new(exchange_id:)
    return unclaimed(exchange_id, blank, token) unless claims?(token, exchange_id)
    return unanswered(exchange_id, blank, LogLine.t('controllers.builds_request_cards.out_of_time')) if out_of_time?

    read(exchange_id, token, blank, unconfirmed)
  rescue DemoContractError => e
    unanswered(exchange_id, blank, e.message)
  end

  def unanswered(exchange_id, blank, error)
    Rails.logger.warn(LogLine.t('controllers.builds_request_cards.unanswered', error:))
    Followed.new(exchange_id:, answer: nil, wording: CardOutcomeWording.unanswered(request: blank, error:), request: nil)
  end

  # Measured from the first reading of the request, whichever pass it belongs to.
  def out_of_time?
    @reading_deadline ||= Time.current + READING_BUDGET
    Time.current >= @reading_deadline
  end

  def read(exchange_id, token, blank, unconfirmed)
    state = requester_contract.read_state(exchange_id, token:)
    log_unreadable(exchange_id, state) unless state.readable?
    request = (Card::Request.find_by(exchange_id:) if state.readable?)

    Followed.new(exchange_id:, answer: state, request:,
      wording: CardOutcomeWording.new(answer: state, request: request || blank, unconfirmed:))
  end

  # A token the portal did not give, or that names another exchange: never
  # presented, and logged, a portal sealing its tokens wrongly showing here first.
  # The frame sends an empty one where the portal's token route gave none.
  def unclaimed(exchange_id, blank, token)
    Rails.logger.warn(LogLine.t('controllers.builds_request_cards.unclaimed', exchange: exchange_id))
    refused = Demo::ContractAnswer.new(status: 401)
    wording = CardOutcomeWording.new(answer: refused, request: blank, tokenless: token.blank?)
    Followed.new(exchange_id:, answer: refused, wording:, request: nil)
  end

  # The zone says only that it could not read the exchange; the log keeps why —
  # a portal sealing its call tokens under the wrong key shows here first.
  def log_unreadable(exchange_id, state)
    Rails.logger.warn(LogLine.t('controllers.builds_request_cards.unreadable',
      exchange: exchange_id, status: state.status, error: state.error))
  end

  # The claim is read once the signature is the contract's to check: the card
  # holds no key, and presents only a token that names the exchange it reads.
  def claims?(token, exchange_id)
    payload, = JWT.decode(token, nil, false)
    payload.is_a?(Hash) && payload['exchange'] == exchange_id
  rescue JWT::DecodeError
    false
  end

  # The line the card asked in, or the one France prefers where it asked none.
  def unspoken(wording)
    version = carried.specification || EdmSpecification.preferred
    wording.lines.select(&:unspoken?).to_h { |line| [line.evidence_type_uuid, version] }
  end

  def questions(wording) = CardQuestions.new(wording).by_line

  def country_options
    @country_options ||= OFFERED_COUNTRIES
      .map { |code| [CountryTagComponent.label(code, country_names[code]), code] }
      .sort_by { |(_, code)| country_names[code].presence || code }
  end

  def offered_country?(code) = OFFERED_COUNTRIES.include?(code)

  def country_names = @country_names ||= CodeListClient.new.country_names(lang: I18n.locale)

  def requester_contract = @requester_contract ||= RequesterContract.new
end
