module IncomingMessage
  class CollectPending < ApplicationInteractor
    def call
      gateway.pending_messages.message_ids.each do |message_id|
        ProcessIncomingMessageJob.perform_later(message_id)
      end
    end
  end
end
