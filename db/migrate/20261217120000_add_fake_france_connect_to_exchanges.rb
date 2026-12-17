class AddFakeFranceConnectToExchanges < ActiveRecord::Migration[8.1]
  def change
    add_column :exchanges, :fake_france_connect, :boolean, default: false, null: false
  end
end
