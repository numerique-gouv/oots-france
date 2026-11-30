class Declaration
  # The requirements and the procedures declaring them, as the Evidence Broker
  # answers its requirements query (chapter 3.2.4): asked for France, what
  # France declares.
  class RequirementsParser < ResponseParser
    Reading = Data.define(:requirement, :reference_frameworks)

    def requirements = @read

    private

    def read = records(REQUIREMENT).map { |found| read_declared(found) }

    def read_declared(found)
      requirement = read_requirement(found)
      reject_unheld(found, owner: requirement.identifier, ignored: %w[EvidenceTypeList])

      Reading.new(requirement, french(all(found, './sdg:ReferenceFramework')).map { |framework| read_framework(framework, requirement) })
    end

    # `sdg:RelatedTo` carries the procedure code alone: R-LCM-SUB-S040 has a
    # submission carry nothing else there, so a title read beside it is not
    # held.
    def read_framework(found, requirement)
      identifier = required(text(found, './sdg:Identifier'), 'Identifier', owner: 'sdg:ReferenceFramework')

      ReferenceFramework.new(
        identifier:,
        titles: wordings(found, 'Title'),
        descriptions: wordings(found, 'Description'),
        procedure_code: text(found, './sdg:RelatedTo/sdg:Identifier').presence,
        country: country(found),
        requirements: [requirement.identifier],
      )
    end
  end
end
