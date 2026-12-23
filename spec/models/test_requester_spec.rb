require 'rails_helper'

RSpec.describe TestRequester do
  # RG1: fourteen digits, and a Luhn sum that no SIRET has.
  it 'is identified by fourteen digits that are the SIRET of no establishment' do
    digits = described_class::ID.chars.map(&:to_i).reverse
    sum = digits.each_with_index.sum { |digit, index| index.odd? ? (digit * 2).digits.sum : digit }

    expect(described_class::ID).to match(/\A\d{14}\z/)
    expect(sum % 10).not_to eq(0)
  end

  # RG2: what the kit signs with the published key, under the RFC 7638 thumbprint.
  it 'verifies a token signed with the published key' do
    signing_key = JWT::JWK.new(described_class::SIGNING_KEY)
    kid = JWT::JWK::Thumbprint.new(signing_key).to_s
    token = JWT.encode({ 'iss' => described_class::ID }, signing_key.signing_key, 'ES256', kid:)

    payload, = JWT.decode(token, nil, true, algorithms: ['ES256'], jwks: described_class.key_set)

    expect(payload['iss']).to eq(described_class::ID)
  end

  it 'holds the public part of the key alone' do
    expect(described_class.key_set[:keys].sole.keys).not_to include(*PublicKeySet::SECRET_MEMBERS)
  end

  # RG7: the image leaves `kits/` out, so the kit's examples read a copy.
  it 'publishes the same identifier and key to the examples of the kit' do
    file = Rails.root.join('kits/node/examples/test-requester.env').read
    variables = file.scan(/^(\w+)=(.*)$/).to_h.transform_values { |value| value.delete_prefix("'").delete_suffix("'") }

    expect(variables.fetch('OOTS_SIRET')).to eq(described_class::ID)
    expect(JSON.parse(variables.fetch('OOTS_SIGNING_KEY'))).to eq(described_class::SIGNING_KEY)
  end

  describe 'the pages that may frame the card' do
    # RG3.
    it 'admits a page of the workstation under 00, whatever its port' do
      admitted = %w[http://localhost http://localhost:8080 http://127.0.0.1:3999].map do |origin|
        described_class.frames?('00', origin)
      end

      expect(admitted).to all(be(true))
      expect(described_class.framing_sources('00')).to eq(%w[http://localhost:* http://127.0.0.1:*])
    end

    it 'admits no other page, nor any under another procedure' do
      expect(described_class.frames?('00', 'https://localhost:8080')).to be(false)
      expect(described_class.frames?('00', 'http://localhost.example')).to be(false)
      expect(described_class.frames?('T1', 'http://localhost:8080')).to be(false)
      expect(described_class.framing_sources('T1')).to be_empty
    end

    # RG5.
    it 'admits none in production' do
      with_environment('COMMON_SERVICES_ENVIRONMENT' => 'prod') do
        expect(described_class.frames?('00', 'http://localhost:8080')).to be(false)
        expect(described_class.framing_sources('00')).to be_empty
      end
    end
  end
end
