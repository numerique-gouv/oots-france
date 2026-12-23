# The TDD require an address on agents classified `ER`, `EP` and `ERRP`
# (R-EDM-REQ-C073 and its response and error counterparts), and require only
# the country within it: country-only is a valid address, not a truncated one.
class Address
  include ActiveModel::Model
  include ActiveModel::Attributes
  include StrictValidation

  attribute :country, :string, default: 'FR'
  attribute :thoroughfare, :string
  attribute :post_code, :string
  attribute :post_city_name, :string

  validates :country, presence: true, format: { with: /\A[A-Z]{2}\z/, message: :format }

  def postal_lines = [thoroughfare, [post_code, post_city_name].compact_blank.join(' ')].compact_blank
end
