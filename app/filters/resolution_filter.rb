class ResolutionFilter
  include ActiveModel::Model
  include ActiveModel::Attributes
  include SubmittedCriteria

  attribute :procedure_code, :string
  attribute :country_code, :string
  attribute :requirement_id, :string
  attribute :evidence_type_id, :string

  validates_country_code

  def country = country_code.presence&.upcase

  def asked? = valid? && procedure_code.present? && country.present?

  # Compacted after the overrides rather than before, so that choosing another requirement can
  # drop the evidence type chosen under the previous one by passing it as nil.
  def to_query(overrides = {})
    attributes.symbolize_keys.merge(overrides).compact_blank
  end
end
