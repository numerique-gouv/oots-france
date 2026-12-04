class CreateCardRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :card_requests do |t|
      t.string :exchange_id, null: false
      t.string :procedure_code, null: false
      t.string :country_code, null: false
      t.string :requirement_id
      t.string :requirement_name
      t.string :requirement_language
      t.string :evidence_type_list_id
      t.jsonb :combination, default: [], null: false
      t.integer :position, default: 1, null: false
      t.string :evidence_type_id, null: false
      t.string :evidence_type_name
      t.string :evidence_type_language
      t.string :provider_name
      t.string :provider_language
      t.jsonb :provider_classifications, default: {}, null: false
      t.jsonb :preview_descriptions, default: [], null: false
      t.text :preview_address
      t.string :preview_method
      t.text :preview_body
      t.datetime :returned_at
      t.timestamps
      t.index :exchange_id, unique: true
      t.index :created_at
    end
  end
end
