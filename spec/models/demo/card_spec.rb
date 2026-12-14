require 'rails_helper'

RSpec.describe Demo::Card do
  def requirement(uuid)
    Requirement.new(id: "https://sr.acc.oots.tech.ec.europa.eu/requirements/#{uuid}",
      descriptions: { 'FR' => 'Preuve de diplôme' })
  end

  let(:first) { '00000000-0000-4000-8000-000000000001' }
  let(:second) { '00000000-0000-4000-8000-000000000002' }

  describe '.add' do
    it 'keeps the requirement, and nothing else' do
      described_class.add(journey_id: 'parcours', requirement: requirement(first))

      expect(described_class.sole).to have_attributes(requirement_uuid: first,
        requirement_id: "https://sr.acc.oots.tech.ec.europa.eu/requirements/#{first}")
    end

    it 'refuses a second card of the same requirement in one journey' do
      described_class.add(journey_id: 'parcours', requirement: requirement(first))

      expect { described_class.add(journey_id: 'parcours', requirement: requirement(first)) }
        .to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe '.added' do
    it 'gives the cards of one journey, in the order they were added' do
      described_class.add(journey_id: 'parcours', requirement: requirement(second))
      described_class.add(journey_id: 'ailleurs', requirement: requirement(first))
      described_class.add(journey_id: 'parcours', requirement: requirement(first))

      expect(described_class.added('parcours').map(&:requirement_uuid)).to eq([second, first])
    end
  end

  describe '.forget' do
    it 'drops the cards of one journey and no other' do
      described_class.add(journey_id: 'ancien', requirement: requirement(first))
      described_class.add(journey_id: 'autre', requirement: requirement(first))

      described_class.forget('ancien')

      expect(described_class.pluck(:journey_id)).to eq(['autre'])
    end
  end
end
