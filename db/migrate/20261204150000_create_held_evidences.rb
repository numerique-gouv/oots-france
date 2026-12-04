class CreateHeldEvidences < ActiveRecord::Migration[8.1]
  def change
    create_table :held_evidences do |t|
      t.references :exchange, null: false, index: { unique: true }, foreign_key: { on_delete: :cascade }
      t.text :content, null: false
      t.string :mime_type, null: false
      t.string :content_id
      t.datetime :created_at, null: false
    end

    add_column :exchanges, :evidence_held_until, :datetime
    change_column_null :requester_registrations, :delivery_url, true
  end
end
