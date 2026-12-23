# Domibus pushes a SOAP call, not a REST hook: the plugin expects a backend
# implementing `BackendInterface`, whose operations are named in the body.
#
# The notification says a message is there and does not carry it, which
# `retrieveMessage` fetches; nor does a change of status carry its cause, which
# `getMessageErrors` reads.
class PushNotificationParser
  include OotsNamespaces

  RECEIVE_SUCCESS = 'receiveSuccess'.freeze

  # Sent at every change of status of every message, either way round, and
  # without the condition on the PMode that `sendFailure` depends on.
  MESSAGE_STATUS_CHANGE = 'messageStatusChange'.freeze
  WAITING_FOR_RETRY = 'WAITING_FOR_RETRY'.freeze
  SEND_FAILURE = 'SEND_FAILURE'.freeze

  def initialize(xml)
    @document = Nokogiri::XML(xml)
    raise UnreadableMessageError, 'Notification illisible.' if @document.errors.any? || operation.nil?
  end

  def operation = at(document, '//soap:Body/*')&.name

  def message_id = text_at(document, '//soap:Body//*[local-name()="messageID"]')

  def message_status = text_at(document, '//soap:Body//*[local-name()="messageStatus"]')

  def message_arrived? = operation == RECEIVE_SUCCESS

  def delivery_failed?
    operation == MESSAGE_STATUS_CHANGE && [WAITING_FOR_RETRY, SEND_FAILURE].include?(message_status)
  end

  private

  attr_reader :document
end
