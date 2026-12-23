# The header declares the payload and the submission carries it, so
# `cid:<document>@<suffix>` must be minted once and handed to both, or the
# header points at a payload that is not there.
class OutgoingEnvelopeBuilder
  def self.payload_reference(document_id) = "cid:#{document_id}@#{EbmsHeaderBuilder::IDENTIFIER_SUFFIX}"

  delegate :provider, to: :body

  def initialize(body:, attachment: EmptyAttachment.new, **header_attributes)
    @body = body
    @attachment = attachment
    @header_attributes = header_attributes
  end

  def render
    SubmitMessageBuilder.new(body: first_part.content, header:, payload_id:, attachment:).render
  end

  # Chapter 4.8 has the log keep the first MIME part whole. Memoised so that
  # `render` embeds and the journal reads the very same object, rather than two
  # renderings that merely agree.
  def first_part
    @first_part ||= MimePart.new(mime_type: EbmsHeaderBuilder::REGREP_MIME_TYPE,
      content_id: payload_id, content: body.render)
  end

  # Memoised: `EbmsHeaderBuilder` draws a message identifier and a timestamp in
  # its constructor, so a second rendering would describe another message than
  # the one submitted.
  def header
    @header ||= EbmsHeaderBuilder.new(**header_attributes, payload_id:, attachment:).render
  end

  private

  attr_reader :body, :attachment, :header_attributes

  def payload_id = @payload_id ||= self.class.payload_reference(body.document_id)
end
