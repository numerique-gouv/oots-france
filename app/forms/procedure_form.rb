# What the administrator says of one French procedure declaration: the code of
# the `Procedures` list it maps onto, its titles in English and French, and the
# requirements of the catalogue it rests on. `codes` and `offered` are the codes
# and the requirement identifiers the form offered: it accepts nothing else, no
# field letting either be typed.
class ProcedureForm
  include ActiveModel::Model
  include ActiveModel::Attributes

  # R-EB-SUB-C023 (FATAL): « For testing purposes the code '00' can be used. »
  TEST_CODE = '00'.freeze

  attribute :procedure_code, :string
  attribute :title_en, :string
  attribute :title_fr, :string
  attribute :requirements, default: -> { [] }

  attr_reader :codes, :offered

  # R-LCM-SUB-S069 (FATAL): `sdg:RelatedTo` MUST be present.
  validates :procedure_code, presence: true
  # R-EB-SUB-C023 (FATAL): a code of the list `Procedures`, or `00`.
  validates :procedure_code, inclusion: { in: ->(form) { form.codes } }, allow_blank: true
  # The Evidence Broker answers with a title (chapter 3.2.4 §4.2.2), which the
  # submission does not demand (chapter 3.2.5: `Title` 0..n): asked for so
  # that the console and the other member states can name the procedure.
  validates :title_en, presence: true
  # The reading finds a procedure only inside a requirement: one resting on
  # none would leave the directories at the next submission.
  validates :requirements, presence: true
  validate :requirements_offered

  def initialize(codes: [], offered: [], **attributes)
    @codes = codes
    @offered = offered
    super(**attributes)
  end

  # Filled from what the Evidence Broker publishes of one declaration: the
  # `ReferenceFramework`s read under each requirement it rests on.
  def self.from(declared, codes:, offered:)
    framework = declared.first
    new(codes:, offered:, procedure_code: framework.procedure_code, title_en: framework.descriptions['EN'],
      title_fr: framework.descriptions['FR'], requirements: declared.filter_map { |one| one.requirement&.id }.uniq)
  end

  def requirements=(value)
    super(Array(value).compact_blank.uniq)
  end

  # What `Declaration::ProcedureRevision` applies, a blank title standing for
  # one to remove.
  def wording = { procedure_code:, titles: { 'EN' => title_en, 'FR' => title_fr }, requirements: }

  private

  def requirements_offered
    errors.add(:requirements, :inclusion) if (requirements - offered).any?
  end
end
