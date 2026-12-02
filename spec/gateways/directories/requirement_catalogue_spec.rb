require 'rails_helper'

RSpec.describe Directories::RequirementCatalogue do
  it 'reads each requirement of the Evidence Broker as the declaration holds one, its names and descriptions' do
    published = Requirement.new(id: Oots::DeclarationSpecimen::REQUIREMENT, descriptions: { 'EN' => 'Proof of student status' },
      details: { 'EN' => 'Enrolled.' })
    evidence_broker = instance_double(EvidenceBrokerClient, requirements: [published, published])

    catalogue = described_class.new(evidence_broker:)

    expect(catalogue.requirements).to eq([
      Declaration::Requirement.new(identifier: Oots::DeclarationSpecimen::REQUIREMENT, names: { 'EN' => 'Proof of student status' },
        descriptions: { 'EN' => 'Enrolled.' }),
    ])
    expect(catalogue.find(Oots::DeclarationSpecimen::REQUIREMENT)).to be_present
  end

  it "asks France's instance of the Evidence Broker" do
    allow(CommonServicesInstance).to receive(:new).and_call_original

    described_class.new

    expect(CommonServicesInstance).to have_received(:new).with(CommonServicesInstance::EVIDENCE_BROKER, country: 'FR')
  end
end
