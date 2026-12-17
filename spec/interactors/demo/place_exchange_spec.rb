require 'rails_helper'

RSpec.describe Demo::PlaceExchange do
  let(:journey_id) { SecureRandom.uuid }
  let(:requirement_uuid) { SecureRandom.uuid }
  let(:reference) { Demo::Request.reference(journey_id:, requirement_uuid:) }
  let(:requester_contract) { instance_double(RequesterContract) }

  def place(answer)
    allow(requester_contract).to receive(:read_state).with('echange-1', token: 'jeton').and_return(answer)
    described_class.call(exchange_id: 'echange-1', token: 'jeton', journey_id:, requirement_uuid:, requester_contract:)
  end

  def state(status, payload = {}) = Demo::ContractAnswer.new(status:, payload:)

  it 'holds the exchange whose state gives back the reference of the card' do
    expect(place(state(200, 'reference' => reference)).placed).to be(true)
    expect(Demo::Request.exchanges(journey_id:, requirement_uuid:)).to eq(['echange-1'])
  end

  it 'holds nothing of an exchange sealed for another card' do
    expect(place(state(200, 'reference' => "#{journey_id}:#{SecureRandom.uuid}")).placed).to be(false)
    expect(Demo::Request.count).to eq(0)
  end

  it 'answers an exchange already held without reading its state again' do
    Demo::Request.create!(exchange_id: 'echange-1', journey_id:, requirement_uuid:)

    expect(described_class.call(exchange_id: 'echange-1', token: 'jeton', journey_id:, requirement_uuid:,
      requester_contract:).placed).to be(true)
  end

  it 'takes an exchange the contract does not know for one that is not the card’s' do
    expect(place(state(404, 'error' => 'inconnu')).placed).to be(false)
  end

  [401, 503].each do |status|
    it "raises a #{status} of the contract, naming the exchange, rather than taking it for someone else’s" do
      expect { place(state(status, 'error' => 'refus')) }
        .to raise_error(DemoContractError, /echange-1.*#{status}.*refus/)
    end
  end
end
