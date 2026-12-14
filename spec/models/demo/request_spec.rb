require 'rails_helper'

RSpec.describe Demo::Request do
  subject(:request) { described_class.new(exchange_id: 'echange-1', journey_id: 'parcours-1', requirement_uuid: 'exigence') }

  it { is_expected.to validate_presence_of(:exchange_id) }
  it { is_expected.to validate_presence_of(:journey_id) }
  it { is_expected.to validate_presence_of(:requirement_uuid) }

  # Two call tokens asked for one exchange at once both place it: the second
  # finds the row the first wrote, by the unique index, rather than failing.
  it 'finds the exchange another call placed first' do
    described_class.create!(exchange_id: 'echange-1', journey_id: 'parcours-1', requirement_uuid: 'exigence')

    found = described_class.create_or_find_by!(exchange_id: 'echange-1') do |held|
      held.assign_attributes(journey_id: 'parcours-1', requirement_uuid: 'exigence')
    end

    expect(found).to be_persisted
  end

  # OOTS-395 RG21: what the beneficiary token of a card names its case by,
  # within the 128 printable characters the contract admits.
  it 'names the journey and the card in the reference' do
    reference = described_class.reference(journey_id: SecureRandom.uuid, requirement_uuid: SecureRandom.uuid)

    expect(reference).to match(BeneficiaryToken::REFERENCE)
  end

  it 'gives the exchanges of one card of one journey, in the order they were opened' do
    registered_request('premier', journey_id: 'parcours', requirement_uuid: 'carte')
    registered_request('autre-carte', journey_id: 'parcours', requirement_uuid: 'voisine')
    registered_request('autre-parcours', journey_id: 'ailleurs', requirement_uuid: 'carte')
    registered_request('second', journey_id: 'parcours', requirement_uuid: 'carte')

    expect(described_class.exchanges(journey_id: 'parcours', requirement_uuid: 'carte')).to eq(%w[premier second])
  end
end
