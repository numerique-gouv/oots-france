require 'rails_helper'

RSpec.describe DeclarationKeeping::DeclareEvidenceType do
  let(:attributes) do
    { titles: { 'EN' => 'Birth certificate', 'FR' => '' }, descriptions: { 'EN' => '', 'FR' => '' }, formats: ['application/pdf'],
      level_of_assurance: 'Low', requirements: [Oots::DeclarationSpecimen::REQUIREMENT] }
  end
  let(:catalogue) { stub_declaration_catalogue }

  before { Oots::DeclarationSpecimen.new.declaration.persist! }

  it 'leaves nothing missing to the combined submission' do
    described_class.call(attributes:, catalogue:)

    expect(Declaration.load.missing).to be_empty
  end

  it 'refuses a declaration holding two access points, the submission naming one per provider' do
    Declared::AccessService.create!(identifier: 'AP_FR_02', scheme_id: Oots::DeclarationSpecimen::ACCESS_SERVICE.first)

    outcome = described_class.call(attributes:, catalogue:)

    expect(outcome.error[:key]).to eq(:declaration_parties_ambiguous)
    expect(Declared::EvidenceType.count).to eq(2)
  end

  it 'refuses a requirement the Evidence Broker does not publish, and keeps nothing' do
    unpublished = 'https://sr.oots.tech.ec.europa.eu/requirements/aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee'

    outcome = described_class.call(attributes: attributes.merge(requirements: [unpublished]), catalogue:)

    expect(outcome.error[:key]).to eq(:requirement_unpublished)
    expect(Declared::EvidenceType.count).to eq(2)
  end

  it 'refuses a requirement France declared no French evidence meets' do
    Declared::EvidenceTypeList.where(requirement: Declared::Requirement.find_by!(identifier: Oots::DeclarationSpecimen::TEST_REQUIREMENT))
      .find_each { |list| list.update!(match_type: 'NoMatch', evidence_types: []) }

    outcome = described_class.call(attributes: attributes.merge(requirements: [Oots::DeclarationSpecimen::TEST_REQUIREMENT]), catalogue:)

    expect(outcome.error[:key]).to eq(:requirement_answered_by_no_match)
  end
end
