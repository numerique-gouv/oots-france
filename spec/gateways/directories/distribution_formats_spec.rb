require 'rails_helper'

RSpec.describe Directories::DistributionFormats do
  subject(:formats) { described_class.new(country: 'FR', data_service_directory:) }

  let(:data_service_directory) { instance_double(DataServiceDirectoryClient) }
  let(:type) { build(:evidence_type, id: 'https://sr/evidencetypeclassifications/FR/aaa') }

  def service(*formats) = build(:data_service, distributions: formats.map { |format| Distribution.new(format:) })

  it 'gives each format the services distribute a type in, once, asked in the country' do
    allow(data_service_directory).to receive(:data_services)
      .and_return([service('application/json', 'application/pdf'), service('application/pdf')])

    expect(formats.of([type, type])).to eq(type.id => %w[application/json application/pdf])
    expect(data_service_directory).to have_received(:data_services).once
      .with(evidence_type_classification: type.id, country_code: 'FR')
  end

  it 'leaves a type without formats where no service is published for it' do
    allow(data_service_directory).to receive(:data_services)
      .and_raise(CommonServicesError.new('none', code: 'DSD:ERR:0001'))

    expect(formats.of([type])).to eq(type.id => [])
  end

  it 'leaves a type without formats where the directory asks a question first' do
    allow(data_service_directory).to receive(:data_services).and_raise(ProviderClassificationRequired.new('ask'))

    expect(formats.of([type])).to eq(type.id => [])
  end

  it 'raises any other refusal' do
    allow(data_service_directory).to receive(:data_services)
      .and_raise(CommonServicesError.new('refused', code: 'DSD:ERR:0002'))

    expect { formats.of([type]) }.to raise_error(CommonServicesError)
  end

  it 'raises a directory that cannot be reached' do
    allow(data_service_directory).to receive(:data_services).and_raise(CommonServicesError.new('down'))

    expect { formats.of([type]) }.to raise_error(CommonServicesError)
  end
end
