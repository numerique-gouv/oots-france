class AddReachedRequesterAtToHeldEvidences < ActiveRecord::Migration[8.1]
  def change
    add_column :held_evidences, :reached_requester_at, :datetime
  end
end
