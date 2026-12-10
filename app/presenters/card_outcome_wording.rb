# What the request card says of one exchange it follows: what the
# demonstration says, on the state the contract answers and on what the card's
# memory keeps of the request (`Card::Request`).
#
# One difference: the evidence does not travel with the state — it is handed to
# the service provider's server, and the card opens it from the document route
# while France holds it —, so `delivered` is read off the state itself.
class CardOutcomeWording < DemoOutcomeWording
  DELIVERED = 'delivered'.freeze

  # The status `oots:sans-document` reports for every ending no correspondent
  # decided, which the loader and the frame read as it is written here.
  UNAVAILABLE = 'indisponible'.freeze

  def outcome
    return :delivered if !unreadable? && answer.exchange_status == DELIVERED

    super
  end

  delegate :exchange_status, to: :answer

  def format = answer.payload['format']

  # Until when France holds the evidence, and the card offers to open it: absent
  # once the term has passed.
  def document_term = answer.payload['documentARetirerAvant']

  # Read off the state: the card's memory keeps no conversation.
  delegate :conversation_id, to: :answer

  # What became of the request when it ended without a document: the status
  # the contract says, or `indisponible` for every ending no correspondent
  # decided — the list `oots:sans-document` carries.
  def issue
    return UNAVAILABLE if unreadable?

    case outcome
    when :delivered, :pending, :preview then nil
    when :refused, :declined, :deferred then exchange_status
    else UNAVAILABLE
    end
  end

  # The departure page is gone once the user came back; a `preview_required`
  # with no link kept is one the card has still to confirm.
  def awaiting_confirmation? = !unreadable? && answer.preview_required? && !request.preview_link?
end
