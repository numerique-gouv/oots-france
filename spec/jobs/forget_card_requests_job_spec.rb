require 'rails_helper'

RSpec.describe ForgetCardRequestsJob do
  it 'forgets what was asked more than twenty-four hours ago, and nothing since (OOTS-351 RG45)' do
    card_request('aaaaaaaa-0000-4000-8000-00000000000a', created_at: 25.hours.ago)
    kept = card_request('aaaaaaaa-0000-4000-8000-00000000000b', created_at: 23.hours.ago)

    described_class.perform_now

    expect(Card::Request.all).to contain_exactly(kept)
  end
end
