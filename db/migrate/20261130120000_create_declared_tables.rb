class CreateDeclaredTables < ActiveRecord::Migration[8.1]
  def change
    create_declared :requirements do |table|
      table.string :identifier, null: false, index: { unique: true }
      table.jsonb :names, null: false, default: {}
      table.jsonb :descriptions, null: false, default: {}
    end

    create_declared :reference_frameworks do |table|
      table.string :identifier, null: false, index: { unique: true }
      table.jsonb :titles, null: false, default: {}
      table.jsonb :descriptions, null: false, default: {}
      table.string :procedure_code
      table.string :country
    end

    create_table :declared_reference_frameworks_requirements, id: false do |table|
      table.references :reference_framework, null: false, index: false, foreign_key: { to_table: :declared_reference_frameworks, on_delete: :cascade }
      table.references :requirement, null: false, foreign_key: { to_table: :declared_requirements, on_delete: :cascade }
      table.index %i[reference_framework_id requirement_id], unique: true, name: 'index_declared_frameworks_requirements'
    end

    create_declared :evidence_types do |table|
      table.string :classification, null: false, index: { unique: true }
      table.jsonb :titles, null: false, default: {}
      table.jsonb :descriptions, null: false, default: {}
      table.jsonb :distributions, null: false, default: []
    end

    create_declared :evidence_type_lists do |table|
      table.string :identifier, null: false, index: { unique: true }
      table.jsonb :names, null: false, default: {}
      table.string :match_type
      table.jsonb :match_descriptions, null: false, default: {}
      table.string :country
      table.references :requirement, null: false, foreign_key: { to_table: :declared_requirements }
    end

    create_table :declared_evidence_type_lists_evidence_types, id: false do |table|
      table.references :evidence_type_list, null: false, index: false, foreign_key: { to_table: :declared_evidence_type_lists, on_delete: :cascade }
      table.references :evidence_type, null: false, foreign_key: { to_table: :declared_evidence_types, on_delete: :cascade }
      table.index %i[evidence_type_list_id evidence_type_id], unique: true, name: 'index_declared_lists_evidence_types'
    end

    create_declared :evidence_providers do |table|
      table.string :identifier, null: false
      table.string :scheme_id, null: false
      table.jsonb :names, null: false, default: {}
      table.jsonb :address, null: false, default: {}
      table.string :country
      table.index %i[scheme_id identifier], unique: true
    end

    create_declared :access_services do |table|
      table.string :identifier, null: false
      table.string :scheme_id, null: false
      table.jsonb :names, null: false, default: {}
      table.jsonb :conforms_to, null: false, default: []
      table.index %i[scheme_id identifier], unique: true
    end

    create_declared :data_services do |table|
      table.string :identifier, null: false, index: { unique: true }
      table.references :evidence_type, null: false, foreign_key: { to_table: :declared_evidence_types }
      table.jsonb :titles, null: false, default: {}
      table.jsonb :descriptions, null: false, default: {}
      table.jsonb :distributions, null: false, default: []
      table.string :level_of_assurance
      table.jsonb :notes, null: false, default: {}
      table.references :evidence_provider, null: false, foreign_key: { to_table: :declared_evidence_providers }
      table.references :access_service, null: false, foreign_key: { to_table: :declared_access_services }
    end
  end

  private

  # The `id` in `urn:uuid:` each object carries in the submission, drawn once by
  # the base and kept: the TDD do not promise that the `id` an answer gives an object
  # stays the same.
  def create_declared(name, &)
    create_table(:"declared_#{name}") do |table|
      table.uuid :registry_object_id, null: false, default: -> { 'gen_random_uuid()' }, index: { unique: true }
      yield table
      table.timestamps
    end
  end
end
