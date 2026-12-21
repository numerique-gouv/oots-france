require 'rails_helper'

RSpec.describe Uuid do
  describe 'PATTERN' do
    subject(:pattern) { described_class::PATTERN }

    let(:lower) { '0f8c4a2e-9b1d-4e3f-a6c7-5d2b8e1f0a93' }

    it 'accepts a UUID in lower case' do
      expect(pattern).to match(lower)
    end

    it 'accepts the same UUID in upper case' do
      expect(pattern).to match(lower.upcase)
    end

    it 'refuses what is not a UUID' do
      expect(pattern).not_to match('pas-un-uuid')
    end

    it 'refuses a UUID with the urn:uuid: prefix' do
      expect(pattern).not_to match("urn:uuid:#{lower}")
    end

    it 'is the pattern every model checking a bare UUID uses' do
      expect([Exchange::UUID, EvidenceProviderClassification::IDENTIFIER, DataService::IDENTIFIER,
              SemanticRepositoryAsset::UUID]).to all(be(pattern))
    end
  end
end
