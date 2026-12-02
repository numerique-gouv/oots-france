class CreateLcmSubmissions < ActiveRecord::Migration[8.1]
  def change
    create_table :lcm_submissions do |table|
      table.string :request_id, null: false, index: { unique: true }
      table.string :state, null: false
      table.string :message_id
      table.datetime :sent_at, null: false
      table.text :header, null: false
      table.text :message, null: false
      table.text :refusal
      table.timestamps
    end

    create_table :lcm_responses do |table|
      table.references :lcm_submission, foreign_key: true
      table.datetime :received_at, null: false
      table.string :action
      table.string :status
      table.string :request_id
      table.text :content
      table.jsonb :exceptions, null: false, default: []
      table.timestamps
    end
  end
end
