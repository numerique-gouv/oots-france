# The French declaration and its LCM submission are withdrawn while that
# workstream is paused (OOTS-518). `down` recreates both tables column for column,
# so that a rollback followed by a revert of the merge brings the feature back.
class DropLcmSubmissions < ActiveRecord::Migration[8.1]
  def up
    drop_table :lcm_responses
    drop_table :lcm_submissions
  end

  def down
    create_table :lcm_submissions do |t|
      t.string :request_id
      t.string :state, null: false
      t.string :message_id
      t.datetime :sent_at
      t.text :header
      t.text :message
      t.text :refusal
      t.timestamps
      t.datetime :opened_at, null: false
      t.string :failure
      t.jsonb :failure_details, default: [], null: false
      t.string :origin
      t.index :request_id, unique: true
    end

    create_table :lcm_responses do |t|
      t.references :lcm_submission, foreign_key: true
      t.datetime :received_at, null: false
      t.string :action
      t.string :status
      t.string :request_id
      t.text :content
      t.jsonb :exceptions, default: [], null: false
      t.timestamps
      t.boolean :from_lcm_party, default: false, null: false
    end
  end
end
