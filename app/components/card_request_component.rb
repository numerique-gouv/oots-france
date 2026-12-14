# One block of the zone of the request card: the block of the demonstration,
# rendered by its own template, with what the card does differently — the
# evidence opens from the document route of the contract, while France holds it
# (OOTS-394 RG1, RG2, RG4), a click that could not load it is said in the
# block, its links left in place (OOTS-407), the correspondent's refusal is
# said in a sentence of the card's own (OOTS-351 RG33), and every refusal of a
# click is OOTS unavailable (OOTS-351 RG8, RG23).
#
# `exchange_id` is the exchange the block follows, which the card's frame asks
# a call token for; `lines` what the button carries of the combination, for
# the request to name what the user saw (OOTS-351 RG16).
class CardRequestComponent < DemoRequestComponent
  UNSAFE_IN_FILE_NAME = %r{[/\\:*?"<>|[:cntrl:]]}

  # `offered`: false for a block said by its status alone, whose type the card
  # can no longer name, and which asks for nothing.
  def initialize(carried:, lines: [], exchange_id: nil, offered: true, **)
    @carried = carried
    @lines = lines
    @exchange_id = exchange_id
    @offered = offered
    super(**)
  end

  def offered? = @offered

  def button_path = helpers.card_request_path

  # The address the link names, for a reader to see where it leads; the
  # browser does not follow it, the route asking a call token a link cannot
  # carry, and `demo-request#open` fetches it under one instead.
  def evidence_path
    helpers.api_held_evidence_path(exchange_id) if exchange_id && delivered? && wording.document_term.present?
  end

  def evidence_link_data = { action: 'demo-request#open' }

  def fetched_evidence? = evidence_path.present?

  # The name the document is saved under: the title the card shows of its type,
  # and the extension of the format the state names — that of the evidence
  # delivered, which the contract guarantees. Stripped of what a file system
  # refuses in a name.
  def evidence_download_name
    extension = OotsMediaType::EXTENSIONS[wording.format]
    return unless evidence_path && extension

    "#{evidence_type.name.gsub(UNSAFE_IN_FILE_NAME, ' ').squish}.#{extension}"
  end

  # The frame reloaded on the exchanges the zone follows, as the portal's page
  # reloads it: a reload resumes them, and never offers to ask a second time.
  def reload_path = helpers.card_path(carried.base.merge(echange: carried.exchanges).compact)

  def carried_params
    carried.carried(type: evidence_type.uuid, reponses: carried.answers, lignes: lines.to_json)
  end

  # What the frame reads of the block, to ask its call token, to fill
  # `oots_echange` and to tell the portal what became of it (OOTS-351 RG29, RG36).
  def block_data
    return { issue: unavailable_issue }.compact unless exchange_id

    { exchange: exchange_id, **state_data, issue: unavailable_issue || (wording.issue if failed?),
      confirm: (exchange_id if confirming?) }.compact
  end

  def failure_title
    return t('components.demo_request_zone.unavailable_title') if refused_click?

    super
  end

  def failure_body
    return t('components.demo_request_zone.unavailable_body') if refused_click?
    return t('components.card_request.refused_body') if refused_by_correspondent?

    super
  end

  private

  attr_reader :carried, :lines, :exchange_id

  def wording = outcome

  def refused_by_correspondent? = wording.present? && !wording.unreadable? && wording.outcome == :refused

  def state_data
    { status: wording.exchange_status, conversation: wording.conversation_id.presence, format: wording.format }
  end

  def unavailable_issue = (CardOutcomeWording::UNAVAILABLE if refused_click?)

  def confirming? = pending? && wording.awaiting_confirmation?
end
