class AddOriginToLcmSubmissions < ActiveRecord::Migration[8.1]
  def change
    add_column :lcm_submissions, :origin, :string
  end
end
