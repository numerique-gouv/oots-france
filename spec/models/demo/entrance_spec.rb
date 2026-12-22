require 'rails_helper'

RSpec.describe Demo::Entrance do
  def kit_example_sirets
    YAML.load_file(Rails.root.join('docker-compose.yml'), aliases: true).fetch('services').values
      .filter_map { |service| service['environment']['OOTS_SIRET'] if service['environment'].is_a?(Hash) }
  end

  describe '.named' do
    it 'finds each entrance by its name' do
      expect(described_class.named('public')).to eq(described_class::PUBLIC)
      expect(described_class.named('console')).to eq(described_class::CONSOLE)
      expect(described_class.named('example')).to eq(described_class::EXAMPLE)
      expect(described_class.named('belgian_example')).to eq(described_class::BELGIAN_EXAMPLE)
    end

    it 'falls back on the console for a name it does not know' do
      expect(described_class.named(nil)).to eq(described_class::CONSOLE)
      expect(described_class.named('ailleurs')).to eq(described_class::CONSOLE)
    end
  end

  # OOTS-408 RG11: the example procedure keeps its visitor apart from the walk.
  it 'keeps the journey and the identity of each entrance apart' do
    held = described_class::ALL.map { |entrance| [entrance.journey_key, *entrance.cookies] }

    expect(held.flatten).to eq(held.flatten.uniq)
    expect(described_class::ALL.map(&:name)).to eq(described_class::ALL.map(&:name).uniq)
    expect(described_class::ALL.map(&:route_prefix)).to eq(described_class::ALL.map(&:route_prefix).uniq)
  end

  # CA8: the fictitious SIRETs of the repository, which `Demo::Registrations`
  # registers, whatever the environment says; OOTS-408 RG26: the example
  # procedure's one that no other registration has — nor the example servers
  # of the Node kit, which `kit_node.feature` registers in the same database;
  # OOTS-409 RG14: the simulated Belgian portal's likewise.
  it 'asks under the SIRET of each entrance, each apart' do
    expect(described_class::ALL.map(&:requester_id)).to eq(%w[00000000000003 00000000000004 00000000000008 00000000000010])
    expect(described_class::ALL.map(&:requester_id)).not_to include(FakePortalController::SIRET, ProviderAgent.demonstration.siret)
    expect(described_class::ALL.map(&:requester_id)).not_to include(*kit_example_sirets)
  end

  # OOTS-408 RG31: the mention of the fake FranceConnect+ is believed under its SIRET too.
  it 'counts the example procedure among the requesters of the demonstration' do
    expect(described_class.requester?('00000000000008')).to be(true)
    expect(described_class.requester?('00000000000010')).to be(true)
    expect(described_class.requester?(FakePortalController::SIRET)).to be(false)
  end

  describe 'the public entrance' do
    it 'opens where the real FranceConnect+ alone is declared' do
      declare_france_connect(real_france_connect)

      expect(described_class::PUBLIC).to be_open
    end

    it 'opens where the fake FranceConnect+ alone is declared' do
      declare_france_connect(fake_france_connect)

      expect(described_class::PUBLIC).to be_open
    end

    it 'stays closed where no FranceConnect+ is declared' do
      allow(Settings).to receive(:france_connect_instances).and_return([])

      expect(described_class::PUBLIC).not_to be_open
    end
  end
end
