require 'rails_helper'

RSpec.describe EvidenceType do
  it { is_expected.to validate_presence_of(:id) }

  # `requests?` is what decides whether France serves at all —
  # `ServedEvidenceType.distribution_for` asks it of each format a type is
  # served in, to choose between the evidence and `EDM:ERR:0007`.
  describe '#requests?' do
    let(:pdf) { described_class::PDF }

    it 'is true of a type distributed in the format asked about' do
      expect(build(:evidence_type).requests?(pdf)).to be(true)
    end

    # `R-EDM-REQ-C032` admits several distributions, and chapter 4.5.1 §3.5
    # names the case: a human-readable format beside a structured one. France
    # serves one, so it answers as soon as it is among them.
    it 'is true whatever rank the format holds among those asked for' do
      expect(build(:evidence_type, distribution_formats: ['application/xml', pdf]).requests?(pdf)).to be(true)
      expect(build(:evidence_type, distribution_formats: [pdf, 'application/xml']).requests?(pdf)).to be(true)
    end

    it 'is false when none of the formats asked for is the one served' do
      expect(build(:evidence_type, distribution_formats: ['application/xml', 'image/png']).requests?(pdf)).to be(false)
    end

    # What a `sdg:DistributedAs` naming no format reads as. The rule counts the
    # element and says nothing of its content, so this type is conformant and
    # simply asks for nothing France serves.
    it 'is false of a distribution that named no format at all' do
      expect(build(:evidence_type, distribution_formats: [nil]).requests?(pdf)).to be(false)
    end
  end

  # Chapter 3.2.4 gives an announced type `0..n` distributions, and it is the
  # only kind ever validated.
  describe 'an announced type without distribution' do
    it 'has no format' do
      expect(build(:evidence_type, distribution_formats: nil).distribution_formats).to eq([])
    end

    it 'is valid' do
      expect(build(:evidence_type, distribution_formats: [])).to be_valid
    end
  end
end
