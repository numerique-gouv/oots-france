# A portal's own professions and postal code are constants a subclass overrides, as
# `BelgianExampleApplicationForm` does.
class ExampleApplicationForm
  include ActiveModel::Model
  include ActiveModel::Attributes

  PROFESSIONS = %w[
    nurse physiotherapist occupational_therapist speech_therapist psychomotor_therapist podiatrist
    radiographer medical_laboratory_technician dietitian orthoptist hearing_aid_specialist optician care_assistant
  ].freeze
  POSTAL_CODE = /\A\d{5}\z/

  UPLOAD = 'upload'.freeze
  RETRIEVE = 'retrieve'.freeze
  SOURCES = [UPLOAD, RETRIEVE].freeze

  attribute :profession, :string
  attribute :street, :string
  attribute :postal_code, :string
  attribute :city, :string
  attribute :diploma_source, :string
  attribute :diploma_file, :string
  attribute :exchanges, :string

  attr_accessor :retrieved_exchange

  validates :profession, :street, :postal_code, :city, :diploma_source, presence: true
  validates :profession, inclusion: { in: ->(form) { form.class::PROFESSIONS } }, allow_blank: true
  validates :diploma_source, inclusion: { in: SOURCES }, allow_blank: true
  validates :diploma_file, presence: true, if: :upload?
  # The summary travels in the flash, a cookie of four kilobytes, encrypted: a character may take
  # four bytes.
  validates :street, :city, :diploma_file, length: { maximum: 100 }
  validates :postal_code, format: { with: ->(form) { form.class::POSTAL_CODE } }, allow_blank: true

  def upload? = diploma_source == UPLOAD

  def retrieve? = diploma_source == RETRIEVE

  def exchange_ids = exchanges.to_s.split

  def not_retrieved! = errors.add(:diploma_source, :not_retrieved)

  def retrieval_unavailable! = errors.add(:diploma_source, :retrieval_unavailable)

  def summary
    {
      'profession' => profession, 'street' => street, 'postal_code' => postal_code, 'city' => city,
      'diploma_file' => (diploma_file if upload?),
      'exchange' => (retrieved_exchange if retrieve?),
    }
  end
end
