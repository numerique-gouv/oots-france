require 'rails_helper'

RSpec.describe SemanticRepositoryAsset do
  describe '.base_url' do
    it 'names the environment by its midfix, which production has none of (R-EB-SUB-C001)' do
      expect(described_class.base_url('acc')).to eq('https://sr.acc.oots.tech.ec.europa.eu')
      expect(described_class.base_url('prod')).to eq('https://sr.oots.tech.ec.europa.eu')
    end
  end
end
