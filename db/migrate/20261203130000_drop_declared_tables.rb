class DropDeclaredTables < ActiveRecord::Migration[8.1]
  TABLES = %i[
    declared_reference_frameworks_requirements declared_evidence_type_lists_evidence_types
    declared_data_services declared_evidence_type_lists
    declared_reference_frameworks declared_requirements declared_evidence_types declared_evidence_providers declared_access_services
  ].freeze

  def up
    TABLES.each { |table| drop_table table }
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
