# One block of the zone of the request card: where one evidence type is asked
# for, and where what became of the asking is said — the button, then the
# document, or why there is none. The evidence opens from the document route of
# the contract, while France holds it (OOTS-394 RG1, RG2, RG4), a click that
# could not load it is said in the block, its links left in place (OOTS-407),
# the correspondent's refusal is said in a sentence of the card's own (OOTS-351
# RG33), and every refusal of a click is OOTS unavailable (OOTS-351 RG8, RG23).
#
# It holds only what changes. The evidence type and the provider requirement 27
# of chapter 1 §2 has named stand in the card above and never move, so they are
# not part of what an answer replaces; in a combination of several types, the
# block repeats its rank and the name of its own type, which say which of them
# it reports on.
#
# One component for the six states because it is one place on the screen. A
# click is answered where it was made — the user's eye is on the button — and
# the zone around it answers its address with every block, so what arrives can
# replace what is there.
#
# Only `pending` and `preview` re-ask. A settled block carries no polling at all,
# which is what stops the asking: nothing has to decide to stop.
class CardRequestComponent < ViewComponent::Base
  UNSAFE_IN_FILE_NAME = %r{[/\\:*?"<>|[:cntrl:]]}

  # What the wording under the button says, per outcome. `expired` is the screen's
  # own deadline rather than anything the exchange did — `CardOutcomeWording`
  # says why. `unpresentable` and `unconfirmed` are a preview this page cannot
  # lead the user to, and asking again is all that is left. `unavailable` is a
  # failure no correspondent decided.
  FAILURES = {
    refused: 'refused', unavailable: 'unavailable', expired: 'expired', declined: 'declined',
    deferred: 'deferred', unpresentable: 'unpresentable', unconfirmed: 'unconfirmed',
  }.freeze

  # The endings that are nobody's failure, said in the place of a failure since
  # they too settle the request without a document: the user chose, on the
  # preview space, not to use the document, or the provider announced it for
  # later.
  INFORMATIVE = %i[declined deferred].freeze

  # The outcomes the zone says as something other than a failure.
  STANDING = %i[delivered pending preview].freeze

  # `evidence_type` is a `CardRequestZoneComponent::Type`; `position` its rank
  # among the `count` types of the combination; `queued` a block whose type
  # waits for the document of the one before it.
  #
  # `exchange_id` is the exchange the block follows, which the card's frame asks
  # a call token for; `lines` what the button carries of the combination, for
  # the request to name what the user saw (OOTS-351 RG16); `offered` false for a
  # block said by its status alone, whose type the card can no longer name, and
  # which asks for nothing.
  def initialize(carried:, outcome:, requirement_uuid:, evidence_type:, lines: [], exchange_id: nil, offered: true,
                 position: 1, count: 1, queued: false, failure: nil)
    @carried = carried
    @lines = lines
    @exchange_id = exchange_id
    @offered = offered
    @outcome = outcome
    @requirement_uuid = requirement_uuid
    @evidence_type = evidence_type
    @position = position
    @count = count
    @queued = queued
    @failure = failure
    super()
  end

  def offered? = @offered

  def button_path = helpers.card_request_path

  # The address the link names, for a reader to see where it leads; the
  # browser does not follow it, the route asking a call token a link cannot
  # carry, and `card-request#open` fetches it under one instead.
  def evidence_path
    helpers.api_held_evidence_path(exchange_id) if exchange_id && delivered? && outcome.document_term.present?
  end

  def fetched_evidence? = evidence_path.present?

  # The name the document is saved under: the title the card shows of its type,
  # and the extension of the format the state names — that of the evidence
  # delivered, which the contract guarantees. Stripped of what a file system
  # refuses in a name.
  def evidence_download_name
    extension = OotsMediaType::EXTENSIONS[outcome.format]
    return unless evidence_path && extension

    "#{evidence_type.name.gsub(UNSAFE_IN_FILE_NAME, ' ').squish}.#{extension}"
  end

  def evidence_download_label = t('components.card_request.download_file', file: evidence_download_name)

  # The frame reloaded on the exchanges the zone follows, as the portal's page
  # reloads it: a reload resumes them, and never offers to ask a second time.
  def reload_path = helpers.card_path(carried.base.merge(exchange: carried.exchanges).compact)

  def carried_params
    carried.carried(type: evidence_type.uuid, answers: carried.answers, lines: lines.to_json)
  end

  # What the frame reads of the block, to ask its call token, to fill
  # `oots_exchange` and to tell the portal what became of it (OOTS-351 RG29, RG36).
  def block_data
    return { issue: block_issue, reason: block_reason }.compact unless exchange_id

    { exchange: exchange_id, **state_data, issue: block_issue, reason: block_reason,
      confirm: (exchange_id if confirming?) }.compact
  end

  # Private: outside the class everything is read through the accessors that
  # apply the precedence of `refused_click?`, and a raw read would skirt it.
  private attr_reader :outcome, :failure

  attr_reader :requirement_uuid, :evidence_type, :position, :count

  # A block among others, which says its rank and the name of its type.
  def headed? = count > 1

  # What the block is reporting: a click the contract turned away, or what
  # became of one it accepted. The two can stand together — a refused click
  # leaves the request before in the register — and the click is then the whole
  # of what this block has to say. No exchange holds such a refusal: only the
  # answer to that click says it.
  def refused_click? = failure.present?

  # `queued` while the type before it has no document in hand, whatever this
  # type's own register says: nothing of it is offered until then. Otherwise
  # `idle` before any click, `pending` while the answer is out, `preview` while
  # the user has the preview space to visit, `delivered` once the document is in
  # hand, `failed` for everything else — a refusal the contract returned, an
  # exchange that never opened, a wait this screen gave up on, a contract that
  # could not be read, a document the user chose not to use, a document
  # announced for later.
  def state
    return :queued if @queued
    return :failed if refused_click?
    return :idle if outcome.nil?
    return :failed if outcome.unreadable?

    STANDING.include?(outcome.outcome) ? outcome.outcome : :failed
  end

  def pending? = state == :pending

  def preview? = state == :preview

  # The departure page waits too: the second exchange may settle while the
  # user is away, and the zone then leaves it.
  def polling? = pending? || preview?

  def delivered? = state == :delivered

  def failed? = state == :failed

  def queued? = state == :queued

  # The label of the block's button, which is the same one throughout: asking
  # again after a refusal is a new request and not a retry of the old one —
  # chapter 4.4 §4.1, « a new unique request MUST be issued ».
  def submit_label = t("components.card_request_zone.#{failed? ? 'retry' : 'submit'}")

  # The title of the alert, named by what happened. A click the contract
  # refused is OOTS unavailable, whichever refusal it was (OOTS-351 RG8, RG23).
  def failure_title
    return t('components.card_request_zone.unavailable_title') if refused_click?

    t("components.card_request_zone.#{failure_name}_title")
  end

  # A sentence of the portal's own, and never what the contract said or what an
  # exception carried: those are written for whoever runs the deployment, and
  # stay in the application log, where the reading and the confirmation already
  # write them. The correspondent's refusal has a sentence of the card's own
  # (OOTS-351 RG33).
  def failure_body
    return t('components.card_request_zone.unavailable_body') if refused_click?
    return t('components.card_request.refused_body') if settled_outcome == :refused
    return announcement if settled_outcome == :deferred

    t("components.card_request_zone.#{failure_name}_body")
  end

  # The `EDM:ERR:*` the correspondent returned, where there is one: it is the
  # only thing that says which refusal this was, and the component the journal
  # already uses glosses it.
  #
  # Nothing when the click itself was refused: no exchange was opened, so no
  # correspondent answered, and the outcome still standing beside it belongs to
  # the request before. Showing its code under another refusal's title would
  # name the wrong refusal. Nothing for an announcement either: chapter 4.5.2
  # §2.1 makes it a response carrying `ResponseAvailableDateTime`, and none of
  # the codes of chapter 4.5.3 names a deferral.
  def edm_error_code
    return nil if refused_click? || settled_outcome == :deferred

    outcome&.edm_error_code.presence
  end

  def failure_type = INFORMATIVE.include?(settled_outcome) ? :info : :error

  # What the departure page presents, read off the request the confirmation
  # filled. Public for the template, like the accessors above.
  delegate :preview_address, :preview_description, :preview_description_language, :preview_form?,
    :preview_fields, to: :outcome

  private

  attr_reader :carried, :lines, :exchange_id

  def state_data
    { status: outcome.exchange_status, conversation: outcome.conversation_id.presence, format: outcome.format }
  end

  def block_issue = refused_click? ? CardOutcomeWording::UNAVAILABLE : (outcome.issue if failed?)

  def block_reason = refused_click? ? refused_click_reason : (outcome.reason if failed?)

  # Why the click was refused (OOTS-499 RG1): no token from the portal's route,
  # or the contract's refusal or silence.
  def refused_click_reason
    failure[:key] == :token_route_failed ? 'token_route_failed' : 'request_refused'
  end

  def confirming? = pending? && outcome.awaiting_confirmation?

  # What the contract says became of the request, when that is what the block
  # reports: neither a refused click nor a contract that could not be read.
  def settled_outcome = (outcome.outcome unless refused_click? || outcome.unreadable?)

  # Chapter 4.5.2 §2.5: the portal « may use this information to inform the
  # user to pause the procedure and to return at a later point ».
  def announcement
    date = outcome.announced_for
    return t('components.card_request_zone.deferred_undated_body') if date.nil?

    t('components.card_request_zone.deferred_body',
      date: l(date, format: t('components.card_request_zone.deferred_date')))
  end

  def failure_name = outcome.unreadable? ? 'unreadable' : FAILURES.fetch(outcome.outcome)
end
