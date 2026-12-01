class AddOwnInstancesToDirectorySnapshots < ActiveRecord::Migration[8.1]
  def change
    change_table :directory_snapshots, bulk: true do |table|
      table.string :own_instances, array: true, null: false, default: []
      table.jsonb :absences, null: false, default: {}
    end

    # Answers kept without a version are those of the Commission's production
    # instance, asked under `oots-cs:v2.0`.
    add_column :directory_snapshot_answers, :specification, :string, null: false, default: 'oots-cs:v2.0'
    change_column_default :directory_snapshot_answers, :specification, from: 'oots-cs:v2.0', to: nil
  end
end
