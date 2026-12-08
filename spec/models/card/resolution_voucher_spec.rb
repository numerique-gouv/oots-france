require 'rails_helper'

RSpec.describe Card::ResolutionVoucher do
  include ActiveSupport::Testing::TimeHelpers

  it 'vouches for a minute, and no longer' do
    voucher = described_class.issue

    expect(described_class.valid?(voucher)).to be(true)
    travel_to(2.minutes.from_now) { expect(described_class.valid?(voucher)).to be(false) }
  end

  it 'vouches for nothing it did not sign' do
    expect(described_class.valid?('carte')).to be(false)
  end
end
