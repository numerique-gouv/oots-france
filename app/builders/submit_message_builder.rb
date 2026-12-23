class SubmitMessageBuilder < ApplicationBuilder
  attr_reader :payload_id, :attachment

  def initialize(body:, header:, payload_id:, attachment: EmptyAttachment.new)
    @body = body
    @header = header
    @payload_id = payload_id
    @attachment = attachment
  end

  protected

  def template_name = 'submit_message.xml.erb'

  private

  attr_reader :header

  # `strict_encode64` rather than `encode64`, which breaks the output into
  # 60-character lines. What goes between the `<value>` tags is the base64 and
  # nothing else: a MIME decoder skips characters outside the alphabet, so a
  # stray one travels unnoticed until a gateway rejects the payload.
  def body_in_base64 = Base64.strict_encode64(@body)
end
