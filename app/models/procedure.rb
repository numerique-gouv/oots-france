# The Evidence Broker publishes no procedure as such: what it holds are the
# declarations member states make, each naming the code it maps onto. A
# procedure is therefore built rather than read.
class Procedure
  attr_reader :code, :declarations

  # Blank rather than nil: this holds whatever the caller built its declarations
  # from, and a procedure named « » would reach the path helper, which refuses
  # it.
  def self.group(declarations)
    declarations.group_by(&:procedure_code)
      .reject { |code, _| code.blank? }
      .sort_by { |code, _| order(code) }
      .map { |code, declared| new(code:, declarations: declared) }
  end

  def self.order(code) = [code.sub(/\d+\z/, ''), code[/\d+\z/].to_i]

  def initialize(code:, declarations:)
    @code = code
    @declarations = declarations
  end

  def declarations_by_country
    declarations.select { |declared| declared.country.present? }.group_by(&:country).sort.to_h
  end

  def countries = declarations_by_country.keys

  def requirements = declarations.filter_map(&:requirement).uniq(&:id)

  # Grouped by requirement and not by declaration: a country files several
  # declarations resting on the same one.
  def declared_requirements(country)
    declarations.select { |one| one.country == country }.group_by { |one| one.requirement&.id }
  end
end
