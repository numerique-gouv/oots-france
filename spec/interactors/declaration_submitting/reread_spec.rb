require 'rails_helper'

RSpec.describe DeclarationSubmitting::Reread do
  subject(:outcome) { described_class.call(declaration: submitted, reading: french_directories(answers)) }

  let(:submitted) { french_directories.read }
  let(:answers) { french_answers }

  it 'finds nothing different when the directories publish what was submitted' do
    expect(outcome.difference).to be_none
  end

  context 'when the directories no longer publish a type that was submitted' do
    let(:answers) do
      french_answers.merge({ 'requirement-id' => FrenchDeclarationAnswers::REQUIREMENT, 'country-code' => 'FR' } =>
        answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT, lists: [evidence_type_list(types: [student_status_type])])))
    end

    it 'names it' do
      expect(outcome.difference.added.map(&:key)).to include(FrenchDeclarationAnswers::ATTESTATION)
    end
  end

  context 'when a directory cannot be read' do
    let(:answers) { french_answers.merge({ 'country-code' => 'FR' } => CommonServicesError.new('injoignable')) }

    it 'fails naming the directory' do
      expect(outcome.error).to include(key: :common_services_refused)
    end
  end
end
