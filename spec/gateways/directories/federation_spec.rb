require 'rails_helper'

RSpec.describe Directories::Federation do
  subject(:federation) { described_class.new(evidence_broker:, country_codes: -> { %w[FR IT AT] }) }

  let(:evidence_broker) { instance_double(EvidenceBrokerClient) }
  let(:home) { [shared_home, home_only] }
  let(:italian) { [shared_italian, italian_only] }
  let(:italian_resolution) { 'https://it.example/eb/' }
  let(:austrian_resolution) { 'https://home.example/eb/' }
  let(:home_resolution) { 'https://home.example/eb/' }

  let(:shared_home) do
    build(:requirement, id: 'https://sr.acc.oots.tech.ec.europa.eu/requirements/aaaaaaaa-0000-0000-0000-000000000000',
      descriptions: { 'EN' => 'Wording of the deployment' }, reference_frameworks: [
        build(:reference_framework, procedure_code: 'R1', country: 'FR'),
        build(:reference_framework, procedure_code: 'R1', country: 'IT'),
      ])
  end
  let(:home_only) do
    build(:requirement, id: 'https://sr.acc.oots.tech.ec.europa.eu/requirements/bbbbbbbb-0000-0000-0000-000000000000',
      reference_frameworks: [build(:reference_framework, procedure_code: 'T2', country: 'IT')])
  end
  let(:shared_italian) do
    build(:requirement, id: 'https://sr.oots.tech.ec.europa.eu/requirements/aaaaaaaa-0000-0000-0000-000000000000',
      descriptions: { 'EN' => 'Italian wording' },
      reference_frameworks: [build(:reference_framework, procedure_code: 'T1', country: 'IT')])
  end
  let(:italian_only) do
    build(:requirement, id: 'https://sr.oots.tech.ec.europa.eu/requirements/cccccccc-0000-0000-0000-000000000000',
      reference_frameworks: [build(:reference_framework, procedure_code: 'U1', country: 'IT')])
  end

  before do
    allow(evidence_broker).to receive(:requirements) { |country_code: nil| country_code ? italian : home }
    allow(evidence_broker).to receive(:evidence_type_lists).and_return([])
    allow(CommonServicesInstance).to receive(:new).and_wrap_original do |original, service, **options|
      original.call(service, **options).tap do |instance|
        resolution = { 'IT' => italian_resolution, 'AT' => austrian_resolution }.fetch(options[:country], home_resolution)
        allow(instance).to receive(:base_url) { resolution.is_a?(String) ? resolution : raise(resolution) }
      end
    end
  end

  def uuid(letter) = "#{letter * 8}-0000-0000-0000-000000000000"

  it 'joins a requirement both instances publish under the wording of the deployment' do
    shared = federation.requirement(uuid('a'))

    expect(federation.requirements.count { |found| found.uuid == uuid('a') }).to eq(1)
    expect(shared.label).to eq('Wording of the deployment')
    expect(shared.reference_frameworks.map { |declared| [declared.procedure_code, declared.country] })
      .to eq([%w[R1 FR], %w[T1 IT]])
  end

  it 'sets aside what the deployment holds on a country running its own instance' do
    expect(federation.requirement(uuid('b'))).to be_nil
    expect(federation.procedure('T2')).to be_nil
    expect(federation.procedures_in('IT').map(&:code)).to eq(%w[T1 U1])
  end

  it 'lists a requirement only an instance of a member state publishes, after those of the deployment' do
    expect(federation.requirements.map(&:uuid)).to eq([uuid('a'), uuid('c')])
  end

  it 'asks each instance with the identifier it gave, and the member state with its country' do
    federation.evidence_type_lists(federation.requirement(uuid('a')))

    expect(evidence_broker).to have_received(:evidence_type_lists).with(requirement_id: shared_home.id)
    expect(evidence_broker).to have_received(:evidence_type_lists)
      .with(requirement_id: shared_italian.id, country_code: 'IT')
  end

  it 'asks a member state about every identifier it gives one requirement under' do
    italian << build(:requirement, id: 'https://sr.acc.oots.tech.ec.europa.eu/requirements/cccccccc-0000-0000-0000-000000000000')

    federation.lists(uuid('c'))

    expect(evidence_broker).to have_received(:evidence_type_lists).with(requirement_id: italian_only.id, country_code: 'IT')
    expect(evidence_broker).to have_received(:evidence_type_lists)
      .with(requirement_id: italian.last.id, country_code: 'IT')
  end

  it 'drops the Italian lists the deployment still holds' do
    allow(evidence_broker).to receive(:evidence_type_lists).with(requirement_id: shared_home.id)
      .and_return([build(:evidence_type_list, country: 'FR'), build(:evidence_type_list, country: 'IT')])

    expect(federation.publishing_countries(federation.requirement(uuid('a')))).to eq(%w[FR])
  end

  it 'tries no country when an address is configured' do
    allow(Settings).to receive(:common_services_base_url).and_call_original
    allow(Settings).to receive(:common_services_base_url).with('eb').and_return('https://proxy.example/eb/')

    expect(federation.requirements.map(&:uuid)).to eq([uuid('a'), uuid('b')])
    expect(evidence_broker).not_to have_received(:requirements).with(country_code: 'IT')
  end

  context 'when the Italian instance does not answer' do
    before do
      allow(evidence_broker).to receive(:requirements).with(country_code: 'IT')
        .and_raise(CommonServicesError, 'https://it.example/eb/rest/search : 504')
    end

    it 'shows the other countries, nothing of Italy, and names it' do
      expect(federation.countries).to eq(%w[FR])
      expect(federation.failures.keys).to eq(%w[IT])
      expect(federation.catalogues.size).to eq(1)
    end

    it 'raises its error for a requirement found nowhere, which may be in it' do
      expect { federation.requirement(uuid('c')) }.to raise_error(CommonServicesError, /504/)
    end
  end

  context 'when the Italian record cannot be read' do
    let(:italian_resolution) { CommonServicesInstance::DnsFailure.new('it.eb… : timeout') }

    it 'treats the country as one whose instance could not be read' do
      expect(federation.countries).to eq(%w[FR])
      expect(federation.failures['IT'].message).to include('timeout')
      expect { federation.catalogue_of('IT') }.to raise_error(CommonServicesInstance::DnsFailure)
    end
  end

  it 'treats an Italian instance refusing a requirement for want of anything as publishing nothing' do
    allow(evidence_broker).to receive(:evidence_type_lists).with(requirement_id: italian_only.id, country_code: 'IT')
      .and_raise(CommonServicesError.new('vide', code: 'EB:ERR:0001'))

    expect(federation.evidence_type_lists(federation.requirement(uuid('c')))).to eq([])
    expect(federation.failures).to be_empty
  end

  # Chapter 3.4 §3: a country without a record has no instance of its own.
  context 'when a country publishes no record' do
    let(:austrian_resolution) { CommonServicesInstance::NoRecord.new('at.eb… : aucun enregistrement') }

    it 'reads it from the deployment, with no alert' do
      home.first.reference_frameworks << build(:reference_framework, procedure_code: 'R1', country: 'AT')

      expect(federation.failures).to be_empty
      expect(federation.catalogue_of('AT').country).to be_nil
      expect(federation.procedures_in('AT').map(&:code)).to eq(%w[R1])
    end
  end

  context 'when the Italian instance holds nothing' do
    before do
      allow(evidence_broker).to receive(:requirements).with(country_code: 'IT')
        .and_raise(CommonServicesError.new('vide', code: 'EB:ERR:0001'))
    end

    it 'reads it as an empty catalogue, on every page, with no alert' do
      expect(federation.failures).to be_empty
      expect(federation.catalogues.size).to eq(2)
      expect(federation.asked_about(uuid('a')).map(&:last)).to eq([shared_home.id])
      expect(federation.catalogues.map { |read| federation.swept_count(read) }).to eq([1, 0])
      expect(federation.lists(uuid('a'))).to eq([])
      expect(federation.catalogue_of('IT').procedures_in('IT')).to eq([])
    end
  end

  context 'when the Italian instance gives its requirements, then fails on a sweep' do
    before do
      allow(evidence_broker).to receive(:evidence_type_lists).with(requirement_id: shared_home.id)
        .and_return([build(:evidence_type_list, country: 'FR')])
      allow(evidence_broker).to receive(:evidence_type_lists).with(requirement_id: shared_italian.id, country_code: 'IT')
        .and_raise(CommonServicesError, 'https://it.example/eb/rest/search : 504')
    end

    it 'keeps the deployment’s lists, names Italy, and stops showing it asked' do
      expect(federation.lists(uuid('a')).map(&:country)).to eq(%w[FR])
      expect(federation.failures.keys).to eq(%w[IT])
      expect(federation.catalogues.size).to eq(1)
    end
  end

  # Decided on 2026-12-01: a country whose instance falls during the sweep
  # leaves every requirement's providers, not only those read after it.
  it 'sets aside from every requirement a member state whose instance fails during the sweep' do
    allow(evidence_broker).to receive(:evidence_type_lists).with(requirement_id: shared_home.id)
      .and_return([build(:evidence_type_list, country: 'FR')])
    allow(evidence_broker).to receive(:evidence_type_lists).with(requirement_id: shared_italian.id, country_code: 'IT')
      .and_return([build(:evidence_type_list, country: 'IT')])
    allow(evidence_broker).to receive(:evidence_type_lists).with(requirement_id: italian_only.id, country_code: 'IT')
      .and_raise(CommonServicesError, '504')

    publishing = federation.publishing(federation.requirements)

    expect(publishing.values).to eq([%w[FR], []])
    expect(federation.failures.keys).to eq(%w[IT])
  end

  it 'counts what a sweep asks each instance about' do
    expect(federation.catalogues.map { |read| federation.swept_count(read) }).to eq([1, 2])
  end

  it 'reads a country the deployment hosts from its answer, narrowed to that country' do
    allow(evidence_broker).to receive(:evidence_type_lists).with(requirement_id: shared_home.id)
      .and_return(%w[FR AT IT].map { |country| build(:evidence_type_list, country:) })

    expect(federation.lists_in(uuid('a'), 'AT').map(&:country)).to eq(%w[AT])
  end

  describe 'the lists of a member state under every identifier its instance gives' do
    let(:second_id) { 'https://sr.acc.oots.tech.ec.europa.eu/requirements/cccccccc-0000-0000-0000-000000000000' }
    let(:empty) { CommonServicesError.new('vide', code: 'EB:ERR:0001') }

    before { italian << build(:requirement, id: second_id) }

    def answer(id, with)
      allow(evidence_broker).to receive(:evidence_type_lists)
        .with(requirement_id: id, country_code: 'IT').tap { |stub| with.is_a?(Exception) ? stub.and_raise(with) : stub.and_return(with) }
    end

    it 'keeps what one answers when the other holds nothing' do
      answer(italian_only.id, [build(:evidence_type_list, country: 'IT')])
      answer(second_id, empty)

      expect(federation.lists_in(uuid('c'), 'IT').size).to eq(1)
    end

    it 'shows the refusal when every one holds nothing' do
      answer(italian_only.id, empty)
      answer(second_id, empty)

      expect { federation.lists_in(uuid('c'), 'IT') }.to raise_error(CommonServicesError, 'vide')
    end

    it 'raises any other refusal' do
      answer(italian_only.id, CommonServicesError.new('504'))
      answer(second_id, [build(:evidence_type_list, country: 'IT')])

      expect { federation.lists_in(uuid('c'), 'IT') }.to raise_error(CommonServicesError, '504')
    end
  end

  context 'when the deployment’s own record cannot be read' do
    let(:home_resolution) { CommonServicesInstance::NoRecord.new('fr.eb… : aucun enregistrement') }

    # Rescued as the country's, it would read as a country with no record of
    # its own, and show what the deployment holds on it.
    it 'raises its error, and not as the answer for the country asked about' do
      expect { federation.catalogue_of('IT') }.to raise_error(CommonServicesInstance::NoRecord, /fr\.eb/)
    end
  end

  it 'resolves no country it was not asked to try' do
    expect(federation.catalogue_of('ZZ').country).to be_nil
    expect(CommonServicesInstance).not_to have_received(:new).with('eb', country: 'ZZ')
  end

  it 'tries the countries the deployment declares when the code list cannot be read' do
    federation = described_class.new(evidence_broker:, country_codes: -> { [] })

    expect(federation.procedures_in('IT').map(&:code)).to eq(%w[T1 U1])
  end
end
