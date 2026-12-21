require 'rails_helper'

RSpec.describe LcmResponse do
  describe '.unattributed_since' do
    let(:since) { Time.zone.parse('2026-12-02T10:00:00Z') }
    let!(:named) { response(request_id: 'urn:uuid:x', from_lcm_party: false) }
    let!(:anonymous) { response(request_id: nil, from_lcm_party: true) }

    def response(request_id:, from_lcm_party:)
      described_class.create!(received_at: since + 1.minute, request_id:, from_lcm_party:)
    end

    before { response(request_id: nil, from_lcm_party: false) }

    it 'keeps those naming a request, whoever sent them, and those naming none from the LCM access point' do
      expect(described_class.unattributed_since(since)).to contain_exactly(named, anonymous)
    end

    it 'keeps, of those naming no request, the ones the LCM access point sent' do
      expect(described_class.unattributed_since(since, named: false)).to contain_exactly(anonymous)
    end
  end
end
