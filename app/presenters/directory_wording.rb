class DirectoryWording
  def initialize(names:, articles:, procedures: {})
    @names = names
    @procedures = procedures
    @wording = CountryWording.new(names:, articles:)
  end

  # For a heading, which cannot carry a label: a `<p>` has no business inside
  # an `<h2>`.
  def named_country(code) = CountryTagComponent.label(code, @names[code])

  def flagged(code, subject) = [CountryTagComponent.flag(code), subject].compact.join(' ')

  def in_country(code) = @wording.in(code)

  def of_country(code) = @wording.of(code)

  def named_or_code(code) = @wording.named(code)

  def declaration_summary(**) = @wording.declaration(**)

  # The wording of a procedure code, which the directory does not publish: it
  # returns the code alone, and the wording lives in the code list.
  def named_procedure(code) = ProcedureComponent.label(code, @procedures[code])

  def procedure_hint(code) = ProcedureComponent.hint(@procedures[code])

  def full_named_procedure(code) = ProcedureComponent.label(code, @procedures[code], limit: nil)
end
