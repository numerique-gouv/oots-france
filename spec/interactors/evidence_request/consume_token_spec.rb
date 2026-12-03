require 'rails_helper'

RSpec.describe EvidenceRequest::ConsumeToken do
  let(:clock) { instance_double(Clock, now: Time.zone.parse('2026-12-02T10:00:00Z')) }
  let(:spent) do
    { requester: build(:evidence_requester), token_id: 'jeton-1', token_expiry: Time.zone.parse('2026-12-02T10:04:00Z'),
      clock: }
  end

  it 'spends a token presented for the first time' do
    expect(described_class.call(**spent)).to be_success
  end

  it 'refuses a token presented a second time, as an invalid token' do
    described_class.call(**spent)

    expect(described_class.call(**spent).error).to include(key: :invalid_token)
  end
end
