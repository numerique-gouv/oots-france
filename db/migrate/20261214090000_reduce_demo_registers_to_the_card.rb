# The demonstration procedure plays the request card (OOTS-395): it keeps, by
# journey and by card, the exchanges its cards opened, and nothing of what the
# card says — neither the names, the country, the preview, nor the evidence —,
# and its added cards are their requirement alone.
class ReduceDemoRegistersToTheCard < ActiveRecord::Migration[8.1]
  REQUEST_COLUMNS = {
    conversation_id: [:string, { null: false }], country_code: :string, evidence: :binary, evidence_digest: :string,
    evidence_received_at: :datetime, evidence_type_language: :string, evidence_type_name: :string,
    procedure_language: :string, procedure_name: :string, provider_language: :string, provider_name: :string,
    requirement_id: :string, requirement_language: :string, requirement_name: :string, specification: :string,
    preview_address: :text, preview_method: :string, preview_body: :text, returned_at: :datetime,
    procedure_code: :string, evidence_type_id: :string, provider_classifications: [:jsonb, { default: {}, null: false }],
    evidence_type_list_id: :string, preview_descriptions: [:jsonb, { default: [], null: false }],
    evidence_mime_type: :string
  }.freeze

  CARD_COLUMNS = {
    country_code: [:string, { null: false }], evidence_type_list_id: :string,
    evidence_types: [:jsonb, { default: [], null: false }], requirement_name: :string, requirement_language: :string
  }.freeze

  # `safety_assured`: no code of this release reads these columns any more.
  def change
    safety_assured do
      remove_all(:demo_requests, REQUEST_COLUMNS)
      remove_all(:demo_cards, CARD_COLUMNS)
      up_only { execute 'DELETE FROM demo_cards WHERE added_at IS NULL' }
      change_column_null :demo_cards, :added_at, false
    end
  end

  private

  def remove_all(table, columns)
    columns.each do |name, (type, options)|
      remove_column table, name, type, **(options || {})
    end
  end
end
