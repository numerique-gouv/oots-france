# The state carries the announced date, which chapter 4.5.2 exists to convey: « … the Online
# Procedure Portal may use this information to inform the user to pause the
# procedure and to return at a later point … ». It carries the format because
# chapter 1 §4.2 leaves any « format transformation » to the portal, which can
# only plan one knowing what it will receive.
class ExchangeState
  def initialize(exchange, preview_link: nil)
    @exchange = exchange
    @preview_link = preview_link
  end

  def to_h
    {
      **identifiers,
      status: exchange.status,
      format: exchange.requested_format,
      edmErrorCode: exchange.edm_error_code,
      **preview,
      **presented_link,
      responseAvailableAt: exchange.response_available_at&.iso8601,
      heldUntil: held_until,
    }.compact
  end

  private

  attr_reader :exchange, :preview_link

  def held_until = (exchange.evidence_held_until.iso8601 if exchange.evidence_held?)

  def identifiers
    { exchange: exchange.exchange_id, conversation: exchange.conversation_id, reference: exchange.reference }
  end

  # Chapter 4.9 v1.2.3 §5 sends a `POST` or a `PUT` with the return address in
  # its body, hence the third field.
  def presented_link
    return {} if preview_link.nil?

    {
      previewLocation: preview_link.address,
      previewMethod: preview_link.http_method,
      previewBody: preview_link.body,
    }
  end

  # The descriptions are what chapter 4.9 §5 has the portal build its launch
  # page from, one per language the correspondent wrote.
  def preview
    return {} unless exchange.preview_required?

    {
      previewLocation: exchange.preview_location,
      previewDescriptions: descriptions.presence,
    }
  end

  def descriptions
    Array(exchange.preview_descriptions).map do |described|
      { language: described['language'], text: described['text'] }
    end
  end
end
