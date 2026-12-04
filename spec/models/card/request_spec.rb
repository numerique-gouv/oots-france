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
end
