# In its own process: the gateway is entitled to a prompt acknowledgement of its
# notification.
#
# **No `retry_on`, deliberately.** The PMode carries `retention_downloaded="0"`,
# so `retrieveMessage` erased the message on the first attempt and a retry
# fails before it can even name the exchange it belonged to. Transient
# failures are absorbed one level down: `EvidenceForwarder` tries the delivery
# again, and `DomibusClient` sends `retrieveMessage` again only when it never
# left, so the destructive read is never repeated.
class ProcessIncomingMessageJob < ApplicationJob
  queue_as :default

  def perform(message_id)
    IncomingMessage::Process.call(message_id:)
  end
end
