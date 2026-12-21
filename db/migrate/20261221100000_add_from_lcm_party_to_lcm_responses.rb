class AddFromLcmPartyToLcmResponses < ActiveRecord::Migration[8.1]
  def change
    add_column :lcm_responses, :from_lcm_party, :boolean, null: false, default: false
  end
end
