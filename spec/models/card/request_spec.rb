require 'rails_helper'

RSpec.describe Card::Request do
  describe 'the answers the user gave' do
    def stored(request)
      described_class.connection.select_value(
        "SELECT provider_classifications FROM card_requests WHERE id = #{request.id}",
      )
    end

    it 'is unreadable in the column that holds it, and read back whole' do
      kept = card_request(provider_classifications: { 'q-1' => 'Sorbonne' })

      expect(stored(kept)).not_to include('Sorbonne')
      expect(stored(kept)).not_to include('q-1')
      expect(described_class.find(kept.id).provider_classifications).to eq('q-1' => 'Sorbonne')
    end

    it 'is stored differently for the same answers twice' do
      first = card_request(provider_classifications: { 'q-1' => 'Sorbonne' })
      second = card_request(SecureRandom.uuid, provider_classifications: { 'q-1' => 'Sorbonne' })

      expect(stored(first)).not_to eq(stored(second))
    end

    it 'reads a request with no answers as none' do
      expect(described_class.find(card_request.id).provider_classifications).to eq({})
    end
  end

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
end
