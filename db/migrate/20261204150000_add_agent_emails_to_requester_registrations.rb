class AddAgentEmailsToRequesterRegistrations < ActiveRecord::Migration[8.1]
  def change
    add_column :requester_registrations, :agent_emails, :string, array: true, null: false, default: []
  end
end
