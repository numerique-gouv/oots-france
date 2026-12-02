require 'rails_helper'

RSpec.describe DeclarationComparison do
  let(:declaration) { Oots::DeclarationSpecimen.new.declaration }
  let(:read_at) { Time.zone.local(2026, 12, 2, 14, 2) }

  describe '.record!' do
    it 'keeps each object a submission would add, modify or remove, by kind and business identifier' do
      published = declaration.with(evidence_types: declaration.evidence_types.first(1),
        data_services: declaration.data_services.map { |service| service.with(level_of_assurance: 'High') })

      comparison = described_class.record!(declaration.difference(published), read_at:)

      expect(comparison.differences).to include(
        { 'group' => 'added', 'kind' => 'evidence_types', 'key' => Oots::DeclarationSpecimen::ATTESTATION },
        { 'group' => 'changed', 'kind' => 'data_services', 'key' => '1e4a95b7-87b9-45cb-a6f3-4f4cba63a8fb' },
      )
      expect(comparison.count).to eq(comparison.differences.size)
    end

    it 'replaces the reading before it' do
      described_class.record_failure!('injoignable', failed_at: read_at)
      described_class.record!(declaration.difference(declaration), read_at:)

      expect(described_class.count).to eq(1)
      expect(described_class.current).to be_up_to_date
    end
  end

  describe 'the marks of an evidence type' do
    subject(:comparison) do
      described_class.new(read_at:, differences: [
        { 'group' => 'added', 'kind' => 'data_services', 'key' => 'nouveau' },
        { 'group' => 'changed', 'kind' => 'evidence_types', 'key' => 'renomme' },
      ])
    end

    it 'says unpublished what a submission would add, its service included' do
      expect(comparison.unpublished?('autre', 'nouveau')).to be(true)
      expect(comparison.published_otherwise?('autre', 'nouveau')).to be(false)
    end

    it 'says published otherwise what a submission would modify' do
      expect(comparison.published_otherwise?('renomme', 'service')).to be(true)
      expect(comparison.unpublished?('renomme', 'service')).to be(false)
    end
  end
end
