require 'rails_helper'

RSpec.describe DeclarationKeeping::Compare do
  subject(:difference) { outcome.difference }

  let(:outcome) { described_class.call(reading: french_directories(answers)) }
  let(:answers) { french_answers }

  before { DeclarationKeeping::Initialize.call!(reading: french_directories) }

  it 'finds nothing to change in a declaration just initialised' do
    expect(difference).to be_none
  end

  context 'when a combination was removed and a title changed in the base' do
    before do
      Declared::EvidenceTypeList.sole.destroy!
      Declared::EvidenceType.find_by!(classification: FrenchDeclarationAnswers::STUDENT_STATUS)
        .update!(titles: { 'FR' => 'Statut étudiant certifié', 'EN' => 'Student status' })
    end

    it 'names the combination under what a submission would remove' do
      expect(difference.removed.map(&:key)).to eq([FrenchDeclarationAnswers::LIST])
    end

    it 'names the type under what it would modify, with the published and the declared title' do
      expect(difference.changed.sole).to have_attributes(
        entry: have_attributes(key: FrenchDeclarationAnswers::STUDENT_STATUS),
        elements: { titles: [{ 'FR' => 'Statut étudiant', 'EN' => 'Student status' },
                             { 'FR' => 'Statut étudiant certifié', 'EN' => 'Student status' }] },
      )
    end
  end

  context 'when the base holds a combination on a requirement the Evidence Broker publishes nothing for' do
    let(:answers) do
      french_answers.merge({ 'requirement-id' => FrenchDeclarationAnswers::REQUIREMENT, 'country-code' => 'FR' } => refusal('EB:ERR:0001'))
    end

    it 'names it under what a submission would add' do
      expect(difference.added.map(&:key)).to include(FrenchDeclarationAnswers::LIST)
    end
  end

  context 'when the base holds no declaration' do
    before { allow(Declaration).to receive(:kept?).and_return(false) }

    it 'fails rather than read everything published as withdrawn' do
      expect(outcome.error[:key]).to eq(:declaration_not_kept)
    end
  end

  context 'when the Evidence Broker refuses otherwise' do
    let(:answers) { french_answers.merge({} => refusal('EB:ERR:0002')) }

    it 'fails naming the directory and the reason, with no difference at all' do
      expect(outcome.error).to include(key: :common_services_refused, errors: [a_string_starting_with('Evidence Broker : EB:ERR:0002')])
      expect(difference).to be_nil
    end
  end

  context 'when the Evidence Broker does not answer' do
    let(:answers) { french_answers.merge({ 'country-code' => 'FR' } => CommonServicesError.new('injoignable')) }

    it 'fails naming the directory, with no difference at all' do
      expect(outcome.error[:errors]).to eq(['Evidence Broker : injoignable (country-code=FR)'])
      expect(difference).to be_nil
    end
  end
end
