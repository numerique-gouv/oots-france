require 'rails_helper'

RSpec.describe DeclarationKeeping::Initialize do
  subject(:outcome) { described_class.call(reading: french_directories(answers)) }

  let(:answers) { french_answers }

  it 'keeps in the base what the directories publish for France, and nothing else' do
    expect(outcome).to be_a_success
    expect(outcome.kept).to be(true)

    expect(Declaration.load.difference(french_directories(answers).read)).to be_none
    expect(Declared::ReferenceFramework.count).to eq(2)
    expect(Declared::EvidenceTypeList.sole.evidence_types.count).to eq(2)
  end

  it 'gives each object a registry identifier of its own' do
    outcome

    identifiers = Declaration.load.entries.map(&:registry_object_id)
    expect(identifiers).to all(match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/))
    expect(identifiers.uniq.size).to eq(identifiers.size)
  end

  it 'refuses to replace a declaration already in the base, and leaves it as it was' do
    described_class.call(reading: french_directories(answers))
    kept = Declaration.load

    expect(outcome).to be_a_failure
    expect(outcome.error[:key]).to eq(:declaration_already_kept)
    expect(Declaration.load).to eq(kept)
  end

  context 'when a data service publishes no distribution and another no level of assurance' do
    let(:answers) do
      french_answers(
        student_status_service: student_status_service(level_of_assurance: nil),
        attestation_service: student_status_service(identifier: '99999999-0000-4000-8000-000000000009',
          classification: FrenchDeclarationAnswers::ATTESTATION, distributions: []),
      )
    end

    it 'names the first and the distribution it lacks, and nothing of the second' do
      expect(outcome.missing).to eq([
        Declaration::Missing.new(:data_services, '99999999-0000-4000-8000-000000000009', 'sdg:DistributedAs', 'R-LCM-SUB-S100'),
      ])
    end

    it 'invents neither the distribution nor the level of assurance' do
      outcome

      expect(Declared::DataService.find_by!(identifier: '99999999-0000-4000-8000-000000000009').distributions).to eq([])
      expect(Declared::DataService.find_by!(identifier: 'ffffffff-0000-4000-8000-000000000006').level_of_assurance).to be_nil
    end
  end

  context 'when the directories publish nothing for France' do
    let(:answers) do
      french_answers.merge(
        { 'country-code' => 'FR' } => refusal('EB:ERR:0001'),
        { 'requirement-id' => FrenchDeclarationAnswers::REQUIREMENT, 'country-code' => 'FR' } => refusal('EB:ERR:0001'),
      )
    end

    it 'keeps nothing, and names every kind of object the submission demands' do
      expect(outcome.missing.map(&:rule)).to match_array(Declaration::REQUIRED_KINDS.values)
      expect(outcome.kept).to be(false)
      expect(Declaration).not_to be_kept
    end
  end

  context 'when the deployment names no directory' do
    it 'fails as a refusal, and keeps nothing' do
      reading = instance_double(Directories::FrenchDeclaration)
      allow(reading).to receive(:read).and_raise(ConfigurationError, 'aucune instance')

      expect(described_class.call(reading:).error).to include(key: :common_services_refused, errors: ['aucune instance'])
      expect(Declaration).not_to be_kept
    end
  end

  context 'when a directory refuses' do
    let(:answers) { french_answers.merge({ 'country-code' => 'FR' } => refusal('EB:ERR:0002')) }

    it 'fails with the reason and keeps nothing' do
      expect(outcome.error).to include(key: :common_services_refused, errors: [a_string_starting_with('Evidence Broker')])
      expect(Declaration).not_to be_kept
    end
  end
end
