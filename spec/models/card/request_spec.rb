require 'rails_helper'

RSpec.describe Card::Request do
  it 'marks the first return from the preview space only' do
    kept = card_request(preview_address: 'https://ap.example/preview')

    described_class.returned!(kept.exchange_id)
    first = kept.reload.returned_at
    described_class.returned!(kept.exchange_id)

    expect(kept.reload.returned_at).to eq(first)
    expect(kept).not_to be_awaiting_return
  end

  it 'marks no return for a request that presented no link' do
    kept = card_request

    described_class.returned!(kept.exchange_id)

    expect(kept.reload.returned_at).to be_nil
  end

  describe '.previewed_at' do
    let(:location) { 'https://fr.example/previsualisation/v1.2/session_1' }

    def previewed(address) = card_request(SecureRandom.uuid, preview_address: address)

    it 'finds the address as the space issued it, or followed by the way back a GET appends' do
      exact = previewed(location)
      with_way_back = previewed("#{location}?returnurl=https%3A%2F%2Fportail.example")

      expect(described_class.previewed_at(location)).to contain_exactly(exact, with_way_back)
    end

    it 'finds no other address that merely starts like it, nor one its wildcards would match' do
      previewed("#{location}0")
      previewed('https://fr.example/previsualisation/v1.2/sessionX1?returnurl=x')

      expect(described_class.previewed_at(location)).to be_empty
    end
  end
end
