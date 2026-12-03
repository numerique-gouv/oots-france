class CreateRequesterRegistrations < ActiveRecord::Migration[8.1]
  def change
    create_table :requester_registrations do |t|
      t.string :siret, null: false, index: { unique: true }
      t.string :name, null: false
      t.string :jwks_url, null: false
      t.string :delivery_url, null: false
      t.string :origins, array: true, null: false, default: []
      t.timestamps
    end

    create_table :requester_registration_procedures do |t|
      t.references :requester_registration, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :procedure_code, null: false
      t.text :preview_exemption_basis
      t.timestamps
    end
    add_index :requester_registration_procedures, %i[requester_registration_id procedure_code], unique: true,
      name: 'index_requester_registration_procedures_uniqueness'

    create_table :presented_tokens do |t|
      t.string :requester_id, null: false
      t.string :jti, null: false
      t.datetime :expires_at, null: false, index: true
      t.timestamps
    end
    add_index :presented_tokens, %i[requester_id jti], unique: true
  end
end
