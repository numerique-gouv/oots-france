# The requirements a procedure imposes, as the Evidence Broker returns them
# (chapter 3.2.4). Every parameter of that query is optional, so the answer is
# either the requirements of one procedure in one jurisdiction or, asked with
# nothing, the whole catalogue the Evidence Broker holds.
class RequirementsResponseParser < CommonServicesResponseParser
  include RequirementReading

  def requirements = @read

  private

  def read = records(REQUIREMENT).map { |declared| build_requirement(declared) }
end
