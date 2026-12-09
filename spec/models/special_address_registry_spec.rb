require 'rails_helper'

RSpec.describe SpecialAddressRegistry do
  # RG1 of OOTS-401.
  %w[
    127.0.0.1 10.0.0.5 172.16.4.2 192.168.1.10 100.64.0.1 169.254.169.254 0.0.0.0 255.255.255.255
    224.0.0.251 192.88.99.2 ::1 :: fc00::1 fd12:3456::1 fe80::1 fe80::1%eth0 ::ffff:127.0.0.1 ff02::1 2001:db8::1
  ].each do |address|
    it "holds #{address} internal" do
      expect(described_class.internal?(address)).to be(true)
    end
  end

  # `192.0.0.9` and `2001:3::1` lie in blocks marked False, inside which the
  # registries mark them True: the most specific block decides.
  %w[8.8.8.8 93.184.215.14 192.0.0.9 2001:4860::8888 2001:3::1 64:ff9b::808:808].each do |address|
    it "holds #{address} public" do
      expect(described_class.internal?(address)).to be(false)
    end
  end
end
