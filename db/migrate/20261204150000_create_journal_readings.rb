# No foreign key to `audit_events`: the journal and its readings each have their
# own purge, and neither may block nor sweep the other.
class CreateJournalReadings < ActiveRecord::Migration[8.1]
  def change
    create_table :journal_readings do |t|
      t.string :administrator_email, null: false
      t.string :kind, null: false
      t.bigint :audit_event_id
      t.string :conversation_id
      t.string :subject_kind
      t.integer :results_count
      t.datetime :created_at, null: false
    end

    add_index :journal_readings, :created_at
  end
end
