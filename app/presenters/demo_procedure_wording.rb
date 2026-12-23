# Both the title and the requirements come from the Evidence Broker answer
# chapter 3.2.4 calls its first query. The title is the one France itself
# declared, nested in that answer as a `ReferenceFramework`, and not the SDG
# title the code list publishes: a member state names its own procedure, and
# that name is what its portal would show.
class DemoProcedureWording
  # `published_name_language` because the code list publishes one column per
  # language and the caller chooses which: a name read in French, declared as
  # English, is what RGAA 8.7 exists to prevent.
  def initialize(code:, requirements:, published_name: nil, published_name_language: nil)
    @code = code
    @requirements = Array(requirements)
    @published_name = published_name
    @published_name_language = published_name_language
  end

  attr_reader :code

  def country_flag = CountryTagComponent.flag(Declaration::COUNTRY)

  def title = declared_title.presence || @published_name

  # The language the title is written in, which the page declares so that a
  # screen reader does not pronounce English as French (RGAA 8.7).
  def title_language
    return declaration.label_language if declared_title.present?

    @published_name_language if @published_name.present?
  end

  def self.untitled = I18n.t('presenters.demo_procedure_wording.untitled')

  delegate :untitled, to: :class

  def requirements_named = @requirements_named ||= named(@requirements)

  private

  def declared_title
    return @declared_title if defined?(@declared_title)

    @declared_title = declaration&.label
  end

  # France declares the same code more than once, under titles of its own; the
  # page stands under the first the directory lists, which is the directory's
  # order and not chance.
  def declaration
    return @declaration if defined?(@declaration)

    @declaration = @requirements.flat_map(&:reference_frameworks)
      .find { |declared| declared.procedure_code == @code && declared.country == Declaration::COUNTRY }
  end

  def named(requirements)
    requirements.filter_map do |requirement|
      label = requirement.label

      [label, requirement.label_language] if label.present?
    end
  end
end
