require 'rails_helper'

RSpec.describe ChosenLanguage do
  describe '.accepted' do
    it 'takes the heaviest of the languages the site speaks' do
      expect(described_class.accepted('de;q=0.9,en;q=0.5,fr;q=0.7')).to eq(:fr)
    end

    it 'keeps the order of the header between equal weights' do
      expect(described_class.accepted('en,fr')).to eq(:en)
      expect(described_class.accepted('fr,en')).to eq(:fr)
    end

    it 'reads the primary subtag, whatever its case' do
      expect(described_class.accepted('FR-be')).to eq(:fr)
    end

    it 'never takes a language weighted zero' do
      expect(described_class.accepted('fr;q=0,en;q=0.1')).to eq(:en)
      expect(described_class.accepted('fr;q=0')).to be_nil
    end

    it 'answers nothing for a header naming neither language, empty or unreadable' do
      ['de-DE,de;q=0.9', '*', '', nil, ';;,q=x,,'].each do |header|
        expect(described_class.accepted(header)).to be_nil
      end
    end
  end
end
