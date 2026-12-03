class AddReferenceToExchanges < ActiveRecord::Migration[8.1]
  def change
    add_column :exchanges, :reference, :string, limit: 128
  end
end
