class ReferenceFramework
  include ActiveModel::Model
  include ActiveModel::Attributes
  include Described

  attribute :id, :string
  attribute :procedure_code, :string
  attribute :country, :string

  attr_reader :descriptions, :details
  attr_accessor :requirement

  def initialize(attributes = {})
    @descriptions = attributes.delete(:descriptions) || {}
    @details = attributes.delete(:details) || {}
    super
  end
end
