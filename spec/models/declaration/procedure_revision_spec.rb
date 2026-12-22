require 'rails_helper'

# Against what the directories publish for France in `FrenchDeclarationAnswers`:
# two procedures, `T1` and `T2`, rest on `REQUIREMENT`, which a French
# combination also meets; `OTHER_REQUIREMENT` carries nothing French.
RSpec.describe Declaration::ProcedureRevision do
  subject(:revision) { described_class.new(wording:, uuid: Oots::SequentialUuids.new(prefix: '12345678-0000-4000-8000')) }

  let(:wording) { { procedure_code: '00', titles: { 'EN' => 'Test procedure', 'FR' => '' }, requirements: [] } }
  let(:declaration) { french_directories.read }
  let(:tested_requirement) { declaration.requirements.find { |found| found.key == FrenchDeclarationAnswers::REQUIREMENT } }
  let(:other_requirement) do
    Declaration::Requirement.new(identifier: FrenchDeclarationAnswers::OTHER_REQUIREMENT,
      names: { 'EN' => 'Proof of enrolment' }, descriptions: { 'EN' => 'Enrolled somewhere.' })
  end
  let(:t1) { '11111111-0000-4000-8000-000000000001' }

  def framework_of(revised, identifier) = revised.reference_frameworks.find { |found| found.key == identifier }

  def requirement_keys(revised) = revised.requirements.map(&:key)

  # CA9 and CA10 of OOTS-440.
  describe '#add' do
    subject(:revised) { revision.add(declaration, [tested_requirement, other_requirement]) }

    let(:added) { revised.reference_frameworks.find { |found| found.key.start_with?('12345678') } }

    it 'adds a French procedure under a fresh UUID, with the code and the titles typed, beside the published ones' do
      expect(added).to have_attributes(identifier: /\A12345678-0000-4000-8000-\h{12}\z/, procedure_code: '00', country: 'FR',
        titles: { 'EN' => 'Test procedure' }, descriptions: {})
      expect(revised.reference_frameworks.map(&:key)).to include(t1, '22222222-0000-4000-8000-000000000002')
    end

    it 'rests it on each requirement chosen, which the message then carries as the Evidence Broker publishes it' do
      expect(added.requirements).to eq([FrenchDeclarationAnswers::REQUIREMENT, FrenchDeclarationAnswers::OTHER_REQUIREMENT].sort)
      expect(revised.requirements).to include(other_requirement)
      expect(revised.requirements.count { |found| found.key == FrenchDeclarationAnswers::REQUIREMENT }).to eq(1)
    end

    it 'leaves nothing else changed' do
      expect(revised.with(reference_frameworks: declaration.reference_frameworks, requirements: declaration.requirements))
        .to eq(declaration)
    end

    # CA13 of OOTS-488: the combinations of a requirement serve every procedure resting on it.
    it 'creates no type, combination nor data service for a requirement France already meets' do
      expect(revised).to have_attributes(evidence_types: declaration.evidence_types,
        evidence_type_lists: declaration.evidence_type_lists, data_services: declaration.data_services)
    end
  end

  describe '#change' do
    subject(:revised) { revision.change(described, t1, requirements) }

    let(:described) do
      declaration.with(reference_frameworks: declaration.reference_frameworks.map do |found|
        found.key == t1 ? found.with(descriptions: { 'EN' => 'Funding.' }, titles: found.titles.merge('DE' => 'Verfahren')) : found
      end)
    end
    let(:wording) { { procedure_code: 'T3', titles: { 'EN' => 'Renamed', 'FR' => '' }, requirements: [] } }
    let(:requirements) { [tested_requirement] }

    # CA11 of OOTS-440.
    it 'keeps its identifier and descriptions, rewrites the English title, drops the French one emptied, keeps another language' do
      expect(framework_of(revised, t1)).to have_attributes(procedure_code: 'T3', country: 'FR',
        titles: { 'EN' => 'Renamed', 'DE' => 'Verfahren' }, descriptions: { 'EN' => 'Funding.' })
      expect(revised.reference_frameworks.size).to eq(declaration.reference_frameworks.size)
    end

    # CA12 of OOTS-440.
    context 'when it comes to rest on another requirement' do
      let(:requirements) { [other_requirement] }

      it 'links it there, and keeps the first one, which another French procedure and a combination still name' do
        expect(framework_of(revised, t1).requirements).to eq([FrenchDeclarationAnswers::OTHER_REQUIREMENT])
        expect(requirement_keys(revised)).to contain_exactly(FrenchDeclarationAnswers::REQUIREMENT, FrenchDeclarationAnswers::OTHER_REQUIREMENT)
      end
    end

    context 'when a combination alone still names the requirement left' do
      let(:described) do
        declaration.with(reference_frameworks: declaration.reference_frameworks.map do |found|
          found.key == t1 ? found : found.with(requirements: [FrenchDeclarationAnswers::OTHER_REQUIREMENT])
        end)
      end
      let(:requirements) { [other_requirement] }

      it 'keeps it in what is submitted' do
        expect(described.reference_frameworks.flat_map(&:requirements) - [FrenchDeclarationAnswers::OTHER_REQUIREMENT]).to eq([FrenchDeclarationAnswers::REQUIREMENT])
        expect(requirement_keys(revised)).to include(FrenchDeclarationAnswers::REQUIREMENT)
      end
    end

    context 'when a requirement no French procedure nor combination names any longer is left' do
      let(:described) do
        declaration.with(
          reference_frameworks: declaration.reference_frameworks.map do |found|
            found.key == t1 ? found.with(requirements: [*found.requirements, FrenchDeclarationAnswers::OTHER_REQUIREMENT]) : found
          end,
          requirements: [*declaration.requirements, other_requirement],
        )
      end

      it 'takes it out of what is submitted' do
        expect(requirement_keys(revised)).to eq([FrenchDeclarationAnswers::REQUIREMENT])
      end
    end

    it 'refuses a procedure the directories no longer publish' do
      expect { revision.change(declaration, '99999999-0000-4000-8000-000000000009', requirements) }
        .to raise_error(Declaration::Revision::Refusal) { |error| expect(error.key).to eq(:procedure_unpublished) }
    end
  end
end
