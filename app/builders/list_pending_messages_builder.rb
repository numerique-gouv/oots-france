class ListPendingMessagesBuilder < ApplicationBuilder
  attr_reader :conversation_id

  def initialize(conversation_id: nil)
    @conversation_id = conversation_id
  end

  protected

  def template_name = 'list_pending_messages.xml.erb'
end
