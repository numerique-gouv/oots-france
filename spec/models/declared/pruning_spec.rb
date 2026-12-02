require 'rails_helper'

RSpec.describe Declared::Pruning do
  before { Oots::DeclarationSpecimen.new.declaration.persist! }

  def list(identifier) = Declared::EvidenceTypeList.find_by!(identifier:)

  let(:compound) { list('91ecb80f-c74a-48bd-ad43-2a6f1bdb5a7d') }
  let(:test_list) { list('7f3e2d1c-0b9a-4876-a543-210fedcba987') }

  it 'names the evidence types no other combination holds' do
    expect(described_class.new([compound]).departing_types.map(&:classification)).to eq([Oots::DeclarationSpecimen::STUDENT_STATUS])
    expect(described_class.new([compound, test_list]).departing_types.size).to eq(2)
  end

  it 'removes the combinations, the evidence types leaving with their data service, and the requirements nothing names' do
    described_class.new([test_list]).prune!

    expect(Declared::EvidenceType.count).to eq(2)
    expect(Declared::Requirement.pluck(:identifier)).to eq([Oots::DeclarationSpecimen::REQUIREMENT])

    described_class.new([compound]).prune!

    expect(Declared::EvidenceType.count).to eq(0)
    expect(Declared::DataService.count).to eq(0)
    expect(Declared::Requirement.pluck(:identifier)).to eq([Oots::DeclarationSpecimen::REQUIREMENT])
  end
end
