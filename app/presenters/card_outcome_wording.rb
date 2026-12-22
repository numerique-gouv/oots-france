# What the request card says of one exchange it follows: which of the things
# that can happen did, and the values that go with it.
#
# Built on what the contract answered and on what the card's memory keeps of
# the request (`Card::Request`), never on this deployment's own state: the card
# is a service provider's screen, and it knows exactly what a service provider
# knows. The evidence does not travel with the state — it is handed to the
# service provider's server, and the card opens it from the document route while
# France holds it —, so `delivered` is read off the state itself.
class CardOutcomeWording
  DELIVERED = 'delivered'.freeze

  # The status `oots:no-document` reports for every ending no correspondent
  # decided, which the loader and the frame read as it is written here.
  UNAVAILABLE = 'unavailable'.freeze

  # The states the page has something of its own to say about on the word of
  # the contract alone. An `unmatched` is said as a failure: chapter 4.10 §2.1
  # has the portal tell the user, and the page says the one refusal it has for
  # every failure. A `declined` is the empty list after a preview — chapter 4.9
  # §1, « If there are no pieces of evidence to preview or if the user decides
  # not to use any piece of evidence, the evidence response shall contain an
  # empty registry object list » — and is said as either, nothing in the
  # message telling the two apart. A `deferred` is the Unavailable Response of chapter 4.4
  # §3.3.2, which settles the exchange: « the Online Procedure Portal has an
  # obligation to inform the user accordingly ». Anything else — `pending`,
  # `sent`, a `preview_required` the procedure confirms as it reads it — is
  # still under way as far as the user is concerned. A contract `delivered`
  # is deliberately absent: the document in hand is what settles that one, and
  # `outcome` has already answered before reading here.
  #
  # A `failed` carrying no code is not a refusal: a correspondent that refuses
  # returns one, and so does the expiry sweep, which writes the `EDM:ERR:0005`
  # of a correspondent's timeout. What is left without a code is a failure no
  # correspondent decided — the request was not emitted, did not reach the
  # correspondent's access point, or its answer could not be read or handed
  # over. Chapter 4.10 §4.2, informative, has the
  # portal say then that « the use of OOTS is impossible ».
  OUTCOMES = {
    'failed' => :refused,
    'unmatched' => :refused,
    'declined' => :declined,
    'deferred' => :deferred,
  }.freeze

  # Why an ending is `unavailable`, which `oots:no-document` carries beside it
  # (OOTS-499 RG1), by outcome; an exchange the contract would not read is
  # `exchange_unreadable`.
  REASONS = {
    expired: 'gave_up_waiting', unconfirmed: 'preview_unconfirmed', unpresentable: 'preview_unpresentable',
    unavailable: 'exchange_failed',
  }.freeze

  # The verbs a departure page can follow the link with: a link, or a form. A
  # `PUT`, which chapter 4.9 v1.2.3 §5 allows a correspondent, is one no HTML
  # form sends.
  PRESENTABLE_METHODS = %w[GET POST].freeze

  # How long the zone of the card keeps re-asking before it says so
  # and offers to ask again. The answer comes back on another connection and
  # nothing bounds how long that takes, so the deadline is the screen's and not
  # the exchange's: the exchange carries on, and the register keeps it.
  #
  # Counted here rather than in the browser because the state it qualifies is
  # read here: a tab reopened on a request made an hour ago must be told the
  # same thing as one that has been waiting two minutes, and a counter started
  # at `connect()` would call it fresh. Counted from the return when the user
  # went to preview the document: the time spent there is the user's.
  GIVE_UP_AFTER = 2.minutes

  # The contract unreachable: nothing is known of the exchange, and the page
  # says only what the register holds — the two identifiers it was given. A
  # wording all the same, so that the page has one shape and not two.
  def self.unanswered(request:, error: nil, clock: Clock.new)
    new(answer: Demo::ContractAnswer.unreached(error:), request:, clock:)
  end

  # The conversation is read off the state: the card's memory keeps none.
  delegate :edm_error_code, :exchange_status, :conversation_id, to: :answer
  delegate :exchange_id,
    :evidence_type_name, :evidence_type_language, :provider_name, :provider_language,
    :procedure_name, :procedure_language, :preview_address, to: :request

  # `unconfirmed`: the failure of the confirmation this reading led to, if it
  # failed — `Card::PreviewConfirmationsController` says when one is made.
  # `tokenless`: the exchange was read with no call token, the portal's token
  # route having given none.
  def initialize(answer:, request:, unconfirmed: nil, tokenless: false, clock: Clock.new)
    @answer = answer
    @request = request
    @unconfirmed = unconfirmed
    @tokenless = tokenless
    @clock = clock
  end

  # The state settles a delivery: the card never holds the document.
  def outcome
    return :delivered if !unreadable? && answer.exchange_status == DELIVERED

    settled = settled_outcome

    return settled if settled
    return :unconfirmed if unconfirmed
    return departure if request.awaiting_return?

    # An exchange still under way long after the click. Nothing went wrong that
    # anyone can name — which is why it is said as its own outcome rather than
    # folded into a refusal — and asking again is the only move chapter 4.4 §4.1
    # leaves: « a new unique request MUST be issued ».
    waited_too_long? ? :expired : :pending
  end

  # The contract itself refusing to answer — an exchange it does not know, the
  # feature switch closed. Distinguished from every outcome above: nothing is
  # known of the exchange, which is not the same as knowing it went nowhere.
  def unreadable? = !answer.readable?

  def preview_form? = preview_method == 'POST'

  # The fields of the form a `POST` sends, which the contract hands as
  # `application/x-www-form-urlencoded` — `PreviewLink#body`.
  def preview_fields = URI.decode_www_form(request.preview_body.to_s)

  # The instant the provider announced the evidence for, which an announcement
  # without one says without a date.
  def announced_for = answer.available_at

  # A request still under way, or one whose document is in hand: the card then
  # stays in the country that request went to, since a card naming another over
  # a zone following it would say something no exchange rests on. Exactly the
  # states in which the zone offers no button; once it offers one again, the
  # country may change with it.
  #
  # The departure page is such a state: the request is under way, on the
  # preview space.
  def holds_country? = !unreadable? && %i[pending preview delivered].include?(outcome)

  # The variant of the correspondent's description the departure page shows,
  # chosen at each display: the reader's language, English failing it, the
  # first published failing both — chapter 4.9 §5, « to allow the launch page to
  # be customized to the user's language choice (if known) ».
  def preview_description = chosen_preview_description&.fetch('text', nil)

  def preview_description_language = chosen_preview_description&.fetch('language', nil)

  def format = answer.payload['format']

  # Until when France holds the evidence, and the card offers to open it: absent
  # once the term has passed.
  def document_term = answer.payload['heldUntil']

  # What became of the request when it ended without a document: the status
  # the contract says, or `unavailable` for every ending no correspondent
  # decided — the list `oots:no-document` carries.
  def issue
    return UNAVAILABLE if unreadable?

    case outcome
    when :delivered, :pending, :preview then nil
    when :refused, :declined, :deferred then exchange_status
    else UNAVAILABLE
    end
  end

  # Why the ending is `unavailable`, and nothing for any other.
  def reason
    return unless issue == UNAVAILABLE
    return 'token_route_failed' if tokenless
    return 'exchange_unreadable' if unreadable?

    REASONS.fetch(outcome)
  end

  # The departure page is gone once the user came back; a `preview_required`
  # with no link kept is one the card has still to confirm.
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

  # The departure page, with no deadline: the user is away on the preview space
  # for as long as it takes them, and nothing is expected back before they
  # return — or before the second exchange settles, which `outcome` has already
  # read. A link no form can follow is said rather than presented.
  def departure = PRESENTABLE_METHODS.include?(preview_method) ? :preview : :unpresentable

  # Chapter 4.9 v1.2.3 §4 has `PreviewMethod` absent mean a link, as
  # `PreviewLink#http_method` reads it.
  def preview_method = request.preview_method.presence || PreviewLink::GET

  # A request with no instant to count from has not been recorded, so nothing
  # has been asked and nothing can have waited.
  def waited_too_long?
    return false if request.waiting_since.nil?

    request.waiting_since + GIVE_UP_AFTER < clock.now
  end

  attr_reader :answer, :request, :unconfirmed, :tokenless, :clock
end
