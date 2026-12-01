require 'rails_helper'

RSpec.describe Directories::RecordedInstances do
  subject(:instances) { described_class.new(snapshot) }

  let(:snapshot) do
    take_snapshot(italy: true, absences: { 'IT' => CommonServicesError.new('Service injoignable'),
                                           'AT' => CommonServicesError.new('refus', code: 'DSD:ERR:0004') })
  end

  before { allow(Resolv::DNS).to receive(:open).and_raise('no record is resolved') }

  # A country that failed after giving its requirements stays among those read
  # from their own instance. Austria, read from the deployment's instance, is
  # unreadable without being one the deployment's instance is set aside for.
  it 'answers as OwnInstances does, from the copy alone' do
    expect(instances.readable.keys).to eq(%w[IT])
    expect(instances.unreadable.transform_values { [it.code, it.message] })
      .to eq('AT' => ['DSD:ERR:0004', 'refus'], 'IT' => [nil, 'Service injoignable'])
    expect(instances.codes).to eq(%w[IT])
  end

  it 'raises the error of a country that could not be read' do
    expect { instances.own?('AT') }.to raise_error(CommonServicesError, 'refus')
    expect(instances.own?('FR')).to be(false)
  end
end
