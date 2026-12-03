require 'rails_helper'

RSpec.describe PresentedToken do
  let(:now) { Time.zone.parse('2026-12-02T10:00:00Z') }
  let(:presented) { { requester_id: '00000000000002', jti: 'jeton-1', expires_at: now + 4.minutes, now: } }

  it 'accepts a token the first time' do
    expect(described_class.consume(**presented)).to be(true)
  end

  it 'refuses it the second time' do
    described_class.consume(**presented)

    expect(described_class.consume(**presented)).to be(false)
  end

  it 'accepts the same jti under another requester' do
    described_class.consume(**presented)

    expect(described_class.consume(**presented, requester_id: '00000000000009')).to be(true)
  end

  it 'forgets the tokens that have expired' do
    described_class.consume(**presented, jti: 'ancien', expires_at: now - 1.second)

    described_class.consume(**presented)

    expect(described_class.pluck(:jti)).to eq(['jeton-1'])
  end
end
