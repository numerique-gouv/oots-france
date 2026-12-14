# The answers the user gave to the provider's questions are encrypted at rest
# (OOTS-383), in a text column: a jsonb one would have PostgreSQL renormalise
# the ciphertext. The rows hold the answers in clear and live twenty-four hours
# at most, so both ways delete them rather than convert them.
class EncryptTheAnswersOfTheCardRequests < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      execute 'DELETE FROM card_requests'
      remove_column :card_requests, :provider_classifications
      add_column :card_requests, :provider_classifications, :text
    end
  end

  def down
    safety_assured do
      execute 'DELETE FROM card_requests'
      remove_column :card_requests, :provider_classifications
      add_column :card_requests, :provider_classifications, :jsonb, default: {}, null: false
    end
  end
end
