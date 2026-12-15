# A `submitResponse`: what the gateway called the message we just handed it.
class SubmittedMessageParser
  include OotsNamespaces

  def initialize(xml)
    @document = Nokogiri::XML(xml)
    raise UnreadableMessageError, I18n.t('parsers.plugin_unreadable') if @document.errors.any?
  end

  def message_id = text_at(document, '//soap:Body/ws:submitResponse/messageID')

  private

  attr_reader :document
end
