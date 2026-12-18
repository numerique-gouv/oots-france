require 'rails_helper'

# The readings of France's declaration, on answers captured from the
# acceptance directories.
RSpec.describe 'Reading what the directories publish for France' do
  it 'reads the procedures France declares on a requirement' do
    reading = Declaration::RequirementsParser.new(common_services_answer('eb_requirements_two_fr').first).requirements

    expect(reading.flat_map(&:reference_frameworks).map { [it.identifier, it.procedure_code, it.country] }).to eq([
      %w[72b6bdcf-187c-4070-9dec-22c6efd8ca3c 00 FR],
      %w[92c27c13-5c49-439b-a334-683d736a0cb7 00 FR],
    ])
  end

  it 'reads the combination France publishes on a requirement, and no procedure' do
    parser = Declaration::EvidenceTypesParser.new(common_services_answer('eb_evidence_types_fr').first)

    expect(parser.evidence_type_lists.sole).to have_attributes(
      identifier: '91ecb80f-c74a-48bd-ad43-2a6f1bdb5a7d', country: 'FR',
      requirement: 'https://sr.acc.oots.tech.ec.europa.eu/requirements/00000000-0000-0000-0000-000000000000',
    )
    expect(parser.evidence_types.sole).to have_attributes(titles: { 'EN' => 'FR - Test Evidence Type' }, distributions: [])
  end

  it 'reads a French data service with its provider and access point' do
    reading = Declaration::DataServicesParser.new(common_services_answer('dsd_data_services_fr_1e4a95b7').first).data_services.sole

    expect(reading.data_service.distributions.pluck('format')).to eq(%w[application/json application/pdf])
    expect(reading.evidence_provider.key).to eq(['urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR', '00000000-0000-0000-0000-000000000000'])
    expect(reading.access_service.conforms_to).to eq(%w[oots-edm:v1.2 oots-edm:v2.0])
  end

  # `CommonServicesQuery` caches each of these through `Marshal`.
  {
    Declaration::RequirementsParser => ['eb_requirements_two_fr', :requirements],
    Declaration::CatalogueParser => ['eb_requirements_two_fr', :requirements],
    Declaration::EvidenceTypesParser => ['eb_evidence_types_fr', :evidence_type_lists],
    Declaration::DataServicesParser => ['dsd_data_services_fr_1e4a95b7', :data_services],
  }.each do |parser, (fixture, reader)|
    it "lets #{parser} survive serialisation" do
      read = parser.new(common_services_answer(fixture).first)

      expect(Marshal.load(Marshal.dump(read)).public_send(reader)).to eq(read.public_send(reader))
    end
  end
end
