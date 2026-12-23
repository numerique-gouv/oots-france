# Built on what the contract answered and on what the card's memory keeps of
# the request (`Card::Request`), never on this deployment's own state: the card
# is a service provider's screen, and it knows exactly what a service provider
# knows.
class CardOutcomeWording
  DELIVERED = 'delivered'.freeze

  # The status `oots:no-document` reports for every ending no correspondent
  # decided, which the loader and the frame read as it is written here.
  UNAVAILABLE = 'unavailable'.freeze

  # An `unmatched` is said as a failure: chapter 4.10 §2.1 has the portal tell
  # the user, and the page says the one refusal it has for every failure. A
  # `declined` is the empty list after a preview — chapter 4.9 §1, « If there
  # are no pieces of evidence to preview or if the user decides not to use any
  # piece of evidence, the evidence response shall contain an empty registry
  # object list » — and is said as either, nothing in the message telling the
  # two apart. A `deferred` is the Unavailable Response of chapter 4.4 §3.3.2,
  # which settles the exchange: « the Online Procedure Portal has an obligation
  # to inform the user accordingly ». A contract `delivered` is deliberately
  # absent: `outcome` has already answered before reading here.
  #
  # A `failed` carrying no code is not a refusal: a correspondent that refuses
  # returns one, and so does the expiry sweep, which writes the `EDM:ERR:0005`
  # of a correspondent's timeout. Chapter 4.10 §4.2, informative, has the portal
  # say then that « the use of OOTS is impossible ».
  OUTCOMES = {
    'failed' => :refused,
    'unmatched' => :refused,
    'declined' => :declined,
    'deferred' => :deferred,
  }.freeze

  REASONS = {
    expired: 'gave_up_waiting', unconfirmed: 'preview_unconfirmed', unpresentable: 'preview_unpresentable',
    unavailable: 'exchange_failed',
  }.freeze

  # A `PUT`, which chapter 4.9 v1.2.3 §5 allows a correspondent, is one no HTML
  # form sends.
  PRESENTABLE_METHODS = %w[GET POST].freeze

  # Counted here rather than in the browser: a tab reopened on a request made an
  # hour ago must be told the same thing as one that has been waiting two
  # minutes, and a counter started at `connect()` would call it fresh.
  GIVE_UP_AFTER = 2.minutes

  def self.unanswered(request:, error: nil, clock: Clock.new)
    new(answer: Demo::ContractAnswer.unreached(error:), request:, clock:)
  end

  delegate :edm_error_code, :exchange_status, :conversation_id, to: :answer
  delegate :exchange_id,
    :evidence_type_name, :evidence_type_language, :provider_name, :provider_language,
    :procedure_name, :procedure_language, :preview_address, to: :request

  # `unconfirmed`: the failure of the confirmation this reading led to, if it
  # failed. `tokenless`: the exchange was read with no call token, the portal's
  # token route having given none.
  def initialize(answer:, request:, unconfirmed: nil, tokenless: false, clock: Clock.new)
    @answer = answer
    @request = request
    @unconfirmed = unconfirmed
    @tokenless = tokenless
    @clock = clock
  end

  def outcome
    return :delivered if !unreadable? && answer.exchange_status == DELIVERED

    settled = settled_outcome

    return settled if settled
    return :unconfirmed if unconfirmed
    return departure if request.awaiting_return?

    # Said as its own outcome rather than folded into a refusal: nothing went
    # wrong that anyone can name, and asking again is the only move chapter 4.4
    # §4.1 leaves: « a new unique request MUST be issued ».
    waited_too_long? ? :expired : :pending
  end

  def unreadable? = !answer.readable?

  def preview_form? = preview_method == 'POST'

  def preview_fields = URI.decode_www_form(request.preview_body.to_s)

  def announced_for = answer.available_at

  def holds_country? = !unreadable? && %i[pending preview delivered].include?(outcome)

  # Chapter 4.9 §5: « to allow the launch page to be customized to the user's
  # language choice (if known) ».
  def preview_description = chosen_preview_description&.fetch('text', nil)

  def preview_description_language = chosen_preview_description&.fetch('language', nil)

  def format = answer.payload['format']

  def document_term = answer.payload['heldUntil']

  def issue
    return UNAVAILABLE if unreadable?

    case outcome
    when :delivered, :pending, :preview then nil
    when :refused, :declined, :deferred then exchange_status
    else UNAVAILABLE
    end
  end

  def reason
    return unless issue == UNAVAILABLE
    return 'token_route_failed' if tokenless
    return 'exchange_unreadable' if unreadable?

    REASONS.fetch(outcome)
  end

  def awaiting_confirmation? = !unreadable? && answer.preview_required? && !request.preview_link?

  private

  def chosen_preview_description
    published = Array(request.preview_descriptions)
    wanted = [I18n.locale.to_s, 'EN']

    wanted.lazy.filter_map { |language| published.find { it['language'].to_s.casecmp?(language) } }.first ||
      published.first
  end

  def settled_outcome
    return :unavailable if answer.exchange_status == 'failed' && edm_error_code.blank?

    OUTCOMES[answer.exchange_status]
  end

  def departure = PRESENTABLE_METHODS.include?(preview_method) ? :preview : :unpresentable

  # Chapter 4.9 v1.2.3 §4 has `PreviewMethod` absent mean a link.
  def preview_method = request.preview_method.presence || PreviewLink::GET

  def waited_too_long?
    return false if request.waiting_since.nil?

    request.waiting_since + GIVE_UP_AFTER < clock.now
  end

  attr_reader :answer, :request, :unconfirmed, :tokenless, :clock
end
