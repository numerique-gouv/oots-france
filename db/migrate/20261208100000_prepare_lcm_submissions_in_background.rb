class PrepareLcmSubmissionsInBackground < ActiveRecord::Migration[8.1]
  # The table holds a handful of rows, written one at a time:
  # filling and constraining it in place locks nothing anyone waits on.
  def change
    safety_assured do
      add_column :lcm_submissions, :opened_at, :datetime
      up_only { execute 'UPDATE lcm_submissions SET opened_at = sent_at' }
      change_column_null :lcm_submissions, :opened_at, false

      %i[sent_at request_id header message].each { |column| change_column_null :lcm_submissions, column, true }

      add_column :lcm_submissions, :failure, :string
      add_column :lcm_submissions, :failure_details, :jsonb, null: false, default: []
    end
  end
end
