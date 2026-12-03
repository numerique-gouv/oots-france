require 'rails_helper'

RSpec.describe ExchangeState do
  it 'hands back the reference the service provider gave' do
    exchange = build(:exchange, reference: 'dossier-42')

    expect(described_class.new(exchange).to_h).to include(reference: 'dossier-42')
  end

  it 'says nothing of a reference the service provider never gave' do
    expect(described_class.new(build(:exchange)).to_h).not_to have_key(:reference)
  end
end
