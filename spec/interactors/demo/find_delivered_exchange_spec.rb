require 'rails_helper'

# OOTS-408 RG23, RG29: the exchange the example procedure takes for the diploma
# retrieved, learnt from the contract alone.
RSpec.describe Demo::FindDeliveredExchange do
  let(:journey_id) { SecureRandom.uuid }
  let(:requirement_uuid) { SecureRandom.uuid }
  let(:reference) { Demo::Request.reference(journey_id:, requirement_uuid:) }
  let(:requester_contract) { instance_double(RequesterContract) }

  def state(status, payload = {}) = Demo::ContractAnswer.new(status:, payload:)

  def answer(exchange_id, answer)
    allow(requester_contract).to receive(:read_state).with(exchange_id, token: anything).and_return(answer)
  end

  def find(*exchange_ids)
    described_class.call(exchange_ids:, journey_id:, requirement_uuid:, requester_id: '00000000000008',
      requester_contract:).exchange_id
  end

  it 'finds the exchange of this visitor that was delivered' do
    answer('echange-1', state(200, 'reference' => reference, 'status' => 'preview_required'))
    answer('echange-2', state(200, 'reference' => reference, 'status' => 'delivered'))

    expect(find('echange-1', 'echange-2')).to eq('echange-2')
  end

  it 'takes no exchange delivered to another visitor' do
    answer('echange-1', state(200, 'reference' => "#{journey_id}:autre", 'status' => 'delivered'))

    expect(find('echange-1')).to be_nil
  end

  it 'takes no exchange the contract does not know, nor an identifier that is none' do
    answer('echange-1', state(404, 'error' => 'inconnu'))

    expect(find('echange-1', '../autre')).to be_nil
  end

  it 'raises when the contract cannot be read' do
    answer('echange-1', state(503, 'error' => 'panne'))

    expect { find('echange-1') }.to raise_error(DemoContractError)
  end
end
