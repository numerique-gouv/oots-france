require 'rails_helper'

RSpec.describe CommonServicesInstance do
  subject(:instance) { described_class.new(described_class::DATA_SERVICE_DIRECTORY) }

  let(:resolver) { instance_double(Resolv::DNS) }
  let(:records) { [naptr('!.*!https://query.cs.acc.oots.tech.ec.europa.eu/dsd/!')] }

  before do
    allow(Resolv::DNS).to receive(:open).and_yield(resolver)
    allow(resolver).to receive(:getresources).and_return(records)
  end

  def naptr(regexp, order: 100, preference: 10, flags: 'U')
    Resolv::DNS::Resource::IN::NAPTR.new(order, preference, flags, '', regexp, Resolv::DNS::Name.create('.'))
  end

  it 'builds the name chapter 3.4 templates, in lowercase' do
    expect(instance.name).to eq('fr.dsd.v1.cs.acc.oots.tech.ec.europa.eu')
  end

  # The base URL cannot be built from the template: in production the record
  # answers `https://query.cs.oots.tech.ec.europa.eu/`, with no `prod` segment.
  it 'takes the base URL from the record rather than deriving it' do
    expect(instance.base_url).to eq('https://query.cs.acc.oots.tech.ec.europa.eu/dsd/')
  end

  # RFC 3403 orders by `order` first, then by `preference` within it.
  it 'prefers the record of lowest order, then of lowest preference' do
    allow(resolver).to receive(:getresources).and_return([
      naptr('!.*!https://tardif!', order: 200, preference: 1),
      naptr('!.*!https://retenu!', order: 100, preference: 20),
      naptr('!.*!https://ecarte!', order: 100, preference: 30),
    ])

    expect(instance.base_url).to eq('https://retenu')
  end

  # A non-terminal record names another lookup rather than a URI, and following
  # it is not what chapter 3.4 describes.
  it 'ignores a record that is not terminal' do
    allow(resolver).to receive(:getresources).and_return([naptr('!.*!https://ailleurs!', flags: 'S')])

    expect { instance.base_url }.to raise_error(CommonServicesError, /Aucun enregistrement NAPTR/)
  end

  # RFC 3403 §4.1: the case of a flag is not significant, and chapter 3.4
  # writes it `u`.
  it 'takes a terminal flag written in lowercase' do
    allow(resolver).to receive(:getresources).and_return([naptr('!.*!https://minuscule!', flags: 'u')])

    expect(instance.base_url).to eq('https://minuscule')
  end

  it 'says so when the country publishes no record' do
    allow(resolver).to receive(:getresources).and_return([])

    expect { instance.base_url }.to raise_error(described_class::NoRecord, /Aucun enregistrement NAPTR/)
  end

  it 'refuses a record that does not point at https' do
    allow(resolver).to receive(:getresources).and_return([naptr('!.*!http://query.example/dsd/!')])

    expect { instance.base_url }.to raise_error(described_class::RefusedRecord, /hors https/)
  end

  it 'says so when the record carries no substitution it can read' do
    allow(resolver).to receive(:getresources).and_return([naptr('pas-une-substitution')])

    expect { instance.base_url }.to raise_error(described_class::RefusedRecord, /illisible/)
  end

  it 'raises directory failures every caller already rescues' do
    expect([described_class::NoRecord, described_class::DnsFailure, described_class::RefusedRecord])
      .to all(be < CommonServicesError)
  end

  # This cache is what keeps a NAPTR lookup off every evidence request: the
  # URL is rebuilt before the query's own cache is consulted, so a hit there
  # still passes through here.
  it 'resolves the name only once' do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)

    2.times { instance.base_url }

    expect(resolver).to have_received(:getresources).once
  end

  it 'reports a resolver failure as a directory failure' do
    allow(resolver).to receive(:getresources).and_raise(Resolv::ResolvError, 'DNS injoignable')

    expect { instance.base_url }.to raise_error(described_class::DnsFailure, /Résolution DNS impossible/)
  end

  # Without it, an exhausted resolver returns an empty list and is reported as
  # a country that published no record — and the nameservers have to be carried
  # over, a bare hash leaving `Resolv` with `0.0.0.0` alone.
  it 'asks the resolver to raise its timeouts, keeping the configured nameservers' do
    instance.base_url

    expect(Resolv::DNS).to have_received(:open)
      .with(hash_including(raise_timeout_errors: true, nameserver: Resolv::DNS::Config.default_config_hash[:nameserver]))
  end

  describe '#resolve' do
    it 'asks DNS again, past a cached resolution' do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      instance.base_url
      allow(resolver).to receive(:getresources).and_return([naptr('!.*!https://nouvelle!')])

      expect(instance.resolve).to eq('https://nouvelle')
    end
  end

  context 'when the environment names the instance' do
    around do |example|
      ENV['URL_BASE_DATA_SERVICE_DIRECTORY'] = 'http://web:4001/dsd'
      example.run
    ensure
      ENV.delete('URL_BASE_DATA_SERVICE_DIRECTORY')
    end

    it 'answers that address' do
      expect(instance.base_url).to eq('http://web:4001/dsd')
    end

    # A named instance is one no record describes: resolving anyway would fail
    # wherever DNS is filtered, which is the case this exists to serve.
    it 'resolves nothing' do
      instance.base_url

      expect(resolver).not_to have_received(:getresources)
    end

    it 'leaves the other service to its record' do
      broker = described_class.new(described_class::EVIDENCE_BROKER)

      expect(broker.base_url).to eq('https://query.cs.acc.oots.tech.ec.europa.eu/dsd/')
    end
  end

  # Chapter 3.4 §3: the template is instantiated with the `country-code` the
  # query sends, as it is sent.
  describe 'the country of the query' do
    it 'names the record of that country' do
      expect(described_class.new(described_class::EVIDENCE_BROKER, country: 'IT').name)
        .to eq('it.eb.v1.cs.acc.oots.tech.ec.europa.eu')
    end

    it 'names the record of Greece by the code the query sends, not by its ISO one' do
      expect(described_class.new(described_class::DATA_SERVICE_DIRECTORY, country: 'EL').name)
        .to eq('el.dsd.v1.cs.acc.oots.tech.ec.europa.eu')
    end

    it "names the deployment's own country when the query names none" do
      expect(described_class.new(described_class::DATA_SERVICE_DIRECTORY, country: nil).name)
        .to eq('fr.dsd.v1.cs.acc.oots.tech.ec.europa.eu')
    end

    # Chapter 3.4 §2: « These options are exclusive ».
    it 'falls back on no other instance when the country published no record' do
      allow(resolver).to receive(:getresources).and_return([])

      expect { described_class.new(described_class::DATA_SERVICE_DIRECTORY, country: 'XX').base_url }
        .to raise_error(CommonServicesError, /Aucun enregistrement NAPTR pour « xx\.dsd\.v1\.cs\.acc/)
    end
  end

  # Chapter 3.4 §5: each instance comes with its own signing certificates.
  describe '#certificates' do
    let(:italian) { Rails.root.join('config/certificats/services_communs_it_acc.pem').to_s }
    let(:commission_acceptance) { Rails.root.join('config/certificats/services_communs_acc.pem').to_s }

    def certificates(country, **)
      described_class.new(described_class::DATA_SERVICE_DIRECTORY, country:, **).certificates
    end

    it 'are those declared for the country and the environment' do
      expect(certificates('IT')).to eq(italian)
    end

    it "are the Commission's for a country that declares none" do
      expect(certificates('FR')).to eq(commission_acceptance)
    end

    it "are the Commission's for a query naming no country" do
      expect(certificates(nil)).to eq(commission_acceptance)
    end

    # CA5: the trust store follows the environment of the directories, and a
    # `CERTIFICATS_SERVICES_COMMUNS` left over in a `.env.oots` is
    # read by nothing.
    it "are the Commission's of the environment configured, whatever a stale variable names" do
      with_environment('CERTIFICATS_SERVICES_COMMUNS' => '/tmp/autre.pem') do
        expect(certificates('FR')).to eq(commission_acceptance)

        allow(Settings).to receive(:common_services_environment).and_return('prod')
        expect(certificates('FR')).to eq(Rails.root.join('config/certificats/services_communs_prod.pem').to_s)
      end
    end

    it 'read the environment whatever its case, as the DNS name built on it does' do
      allow(Settings).to receive(:common_services_environment).and_return('PROD')

      expect(certificates('FR')).to eq(Rails.root.join('config/certificats/services_communs_prod.pem').to_s)
      expect(certificates('IT')).to eq(Rails.root.join('config/certificats/services_communs_it_prod.pem').to_s)
    end

    it 'refuses an environment chapter 3.4 does not name, naming the variable' do
      allow(Settings).to receive(:common_services_environment).and_return('uat')

      expect { certificates('FR') }.to raise_error(ConfigurationError, /ENVIRONNEMENT_SERVICES_COMMUNS/)
    end

    it 'are those declared for Italy in production, the deployment exchanging there' do
      allow(Settings).to receive(:common_services_environment).and_return('prod')

      expect(certificates('IT')).to eq(Rails.root.join('config/certificats/services_communs_it_prod.pem').to_s)
    end

    it 'are those declared for Italy on the production instance, whatever the environment configured' do
      expect(certificates('IT', environment: described_class::PRODUCTION))
        .to eq(Rails.root.join('config/certificats/services_communs_it_prod.pem').to_s)
    end

    it "are the Commission's production ones for a country that declares none" do
      expect(certificates('FR', environment: described_class::PRODUCTION))
        .to eq(Rails.root.join('config/certificats/services_communs_prod.pem').to_s)
    end

    # A proxy URL stands for the deployment's own instance, whatever the country.
    it "are the Commission's when a proxy URL is configured" do
      allow(Settings).to receive(:common_services_base_url).and_return('http://web:4001/dsd')

      expect(certificates('IT')).to eq(commission_acceptance)
    end
  end

  # OOTS-376: a Commission store accepts any of its certificates, so the unit
  # tells the OOTS one apart; a pinned certificate needs none.
  describe '#signer_unit' do
    def signer_unit(country, **)
      described_class.new(described_class::EVIDENCE_BROKER, country:, **).signer_unit
    end

    it "is OOTS for an instance verified against the Commission's store" do
      expect(signer_unit('FR')).to eq('OOTS')
    end

    it 'is none for Italy, its certificates being pinned, in acceptance and in production' do
      expect([signer_unit('IT'), signer_unit('IT', environment: described_class::PRODUCTION)]).to eq([nil, nil])
    end

    it 'is OOTS for Italy when a proxy URL stands for the Commission' do
      allow(Settings).to receive(:common_services_base_url).and_return('http://web:4001/eb')

      expect(signer_unit('IT')).to eq('OOTS')
    end

    it 'is OOTS on the production instance of a country that declares no certificates' do
      expect(described_class.production(described_class::EVIDENCE_BROKER).signer_unit).to eq('OOTS')
    end
  end

  # The public page of available evidence reads production whatever the
  # deployment exchanges in, and the proxy URLs stand in for the latter alone.
  describe '.production' do
    subject(:production) { described_class.production(described_class::EVIDENCE_BROKER) }

    before { allow(Settings).to receive(:common_services_base_url).and_return('https://mandataire.example') }

    it 'names the production record, whatever the environment configured' do
      expect(production.name).to eq('fr.eb.v1.cs.prod.oots.tech.ec.europa.eu')
    end

    it 'resolves it rather than taking the proxy URL' do
      expect(production.base_url).to eq('https://query.cs.acc.oots.tech.ec.europa.eu/dsd/')
      expect(resolver).to have_received(:getresources).with('fr.eb.v1.cs.prod.oots.tech.ec.europa.eu', anything).at_least(:once)
    end
  end
end
