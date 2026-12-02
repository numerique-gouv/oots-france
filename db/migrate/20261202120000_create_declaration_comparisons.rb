class CreateDeclarationComparisons < ActiveRecord::Migration[8.1]
  def change
    create_table :declaration_comparisons do |table|
      table.datetime :read_at
      table.datetime :failed_at
      table.text :failure_detail
      table.jsonb :differences, default: [], null: false

      table.timestamps
    end

    add_check_constraint :declaration_comparisons, '(read_at IS NULL) <> (failed_at IS NULL)',
      name: 'declaration_comparisons_read_or_failed'
  end
end
