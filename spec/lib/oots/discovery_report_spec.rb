require 'rails_helper'

RSpec.describe Oots::DiscoveryReport do
  subject(:report) { described_class.new }

  let(:resolver) { instance_double(Resolv::DNS) }
  let(:commission) { '!.*!https://query.cs.acc.oots.tech.ec.europa.eu/eb/!' }
  let(:answers) { Hash.new { [naptr(commission)] } }

  before do
    allow(Resolv::DNS).to receive(:open).and_yield(resolver)
    allow(resolver).to receive(:getresources) do |name, _type|
      answer = answers[name]
      answer.is_a?(Exception) ? raise(answer) : answer
    end
  end

  def naptr(regexp)
    Resolv::DNS::Resource::IN::NAPTR.new(100, 10, 'U', '', regexp, Resolv::DNS::Name.create('.'))
  end

  def line(environment, service, country)
    report.lines.find { |line| [line.environment, line.service, line.country] == [environment, service, country] }
  end

  def names
    report.lines.map { |line| CommonServicesInstance.new(line.service, environment: line.environment, country: line.country).name }
  end

  describe 'the names resolved' do
    it 'are thirty countries, two services and two environments, then EU in acceptance alone' do
      expect(report.lines.size).to eq(122)
      expect(report.lines.count { |line| !line.eu? }).to eq(120)
      expect(report.lines.select(&:eu?).map { |line| [line.environment, line.service] })
        .to contain_exactly(%w[acc eb], %w[acc dsd])
    end

    it 'take the countries of the OOTS list the repository holds, Greece as EL' do
      expect(report.lines.reject(&:eu?).map(&:country).uniq).to match_array(IdentifierScheme::OOTS_COUNTRIES - ['EU'])
      expect(names).to include('el.eb.v1.cs.acc.oots.tech.ec.europa.eu')
      expect(names).not_to include(start_with('gr.'))
    end
  end

  describe 'the outcome of a line' do
    it "is the Commission's for a host under ec.europa.eu, national otherwise" do
      answers['it.dsd.v1.cs.prod.oots.tech.ec.europa.eu'] = [naptr('!.*!https://oots.servizisdg.gov.it/dsd/!')]

      expect(line('acc', 'eb', 'FR')).to have_attributes(outcome: :commission, detail: 'https://query.cs.acc.oots.tech.ec.europa.eu/eb/')
      expect(line('prod', 'dsd', 'IT')).to have_attributes(outcome: :national, detail: 'https://oots.servizisdg.gov.it/dsd/')
    end

    it "is the Commission's whatever the case of the host or a final dot, and national for a look-alike host" do
      answers['fr.dsd.v1.cs.prod.oots.tech.ec.europa.eu'] = [naptr('!.*!https://Query.CS.EC.Europa.EU./dsd/!')]
      answers['de.dsd.v1.cs.prod.oots.tech.ec.europa.eu'] = [naptr('!.*!https://notec.europa.eu/dsd/!')]

      expect(line('prod', 'dsd', 'FR').outcome).to eq(:commission)
      expect(line('prod', 'dsd', 'DE').outcome).to eq(:national)
    end

    it 'is printed with its environment, service, country, outcome and address' do
      answers['it.dsd.v1.cs.prod.oots.tech.ec.europa.eu'] = [naptr('!.*!https://oots.servizisdg.gov.it/dsd/!')]

      expect(report.to_s).to match(%r{^prod +dsd +IT +instance nationale +https://oots\.servizisdg\.gov\.it/dsd/$})
    end

    it 'is refused for a record the application would refuse' do
      answers['de.eb.v1.cs.acc.oots.tech.ec.europa.eu'] = [naptr('!.*!http://query.example/eb/!')]
      answers['at.eb.v1.cs.acc.oots.tech.ec.europa.eu'] = [naptr('pas-une-substitution')]

      expect(line('acc', 'eb', 'DE')).to have_attributes(outcome: :refused, detail: /hors https/)
      expect(line('acc', 'eb', 'AT')).to have_attributes(outcome: :refused, detail: /illisible/)
    end

    it 'tells a missing record from a resolver failure, which it names' do
      answers['be.eb.v1.cs.acc.oots.tech.ec.europa.eu'] = []
      answers['bg.eb.v1.cs.acc.oots.tech.ec.europa.eu'] = Resolv::ResolvError.new('DNS resolv timeout: bg.eb')

      expect(line('acc', 'eb', 'BE')).to have_attributes(outcome: :absent)
      expect(line('acc', 'eb', 'BG')).to have_attributes(outcome: :dns_failure, detail: /DNS resolv timeout/)
    end

    it 'goes on past a failure on the first name' do
      answers['at.eb.v1.cs.acc.oots.tech.ec.europa.eu'] = Resolv::ResolvError.new('injoignable')

      expect(report.lines.size).to eq(122)
      expect(report.lines.drop(1).map(&:outcome)).to all(eq(:commission))
    end
  end

  # The deployment's proxy URL and the resolution cache answer an evidence
  # request; the indicator asks what DNS answers now.
  context 'with a proxy URL configured and a resolution already cached' do
    around do |example|
      ENV['URL_BASE_EVIDENCE_BROKER'] = 'http://web:4001/eb'
      example.run
    ensure
      ENV.delete('URL_BASE_EVIDENCE_BROKER')
    end

    before do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      Rails.cache.write('common_services/instance/fr.eb.v1.cs.acc.oots.tech.ec.europa.eu', 'https://ancienne/')
      answers['fr.eb.v1.cs.acc.oots.tech.ec.europa.eu'] = [naptr('!.*!https://nouvelle.ec.europa.eu/eb/!')]
    end

    it 'resolves the name again' do
      expect(line('acc', 'eb', 'FR').detail).to eq('https://nouvelle.ec.europa.eu/eb/')
    end
  end

  describe '#failed?' do
    it 'is false when every name resolves' do
      expect(report).not_to be_failed
    end

    it 'is true as soon as one of the 120 fails' do
      answers['se.dsd.v1.cs.prod.oots.tech.ec.europa.eu'] = []

      expect(report).to be_failed
    end

    it 'is false when EU alone publishes nothing, which is said as a warning' do
      answers['eu.eb.v1.cs.acc.oots.tech.ec.europa.eu'] = []
      answers['eu.dsd.v1.cs.acc.oots.tech.ec.europa.eu'] = []

      expect(report).not_to be_failed
      expect(report.to_s).to include('absent (avertissement)')
    end

    it 'is true when EU fails to resolve' do
      answers['eu.eb.v1.cs.acc.oots.tech.ec.europa.eu'] = Resolv::ResolvError.new('injoignable')

      expect(report).to be_failed
    end
  end

  describe 'the tally' do
    before do
      %w[eb dsd].product(%w[acc prod]).each do |service, environment|
        answers["it.#{service}.v1.cs.#{environment}.oots.tech.ec.europa.eu"] = [naptr('!.*!https://oots.servizisdg.gov.it/!')]
      end
      answers['eu.eb.v1.cs.acc.oots.tech.ec.europa.eu'] = []
      answers['eu.dsd.v1.cs.acc.oots.tech.ec.europa.eu'] = []
    end

    it 'counts the 120 by outcome, and EU apart' do
      expect(report.to_s).to include(<<~TALLY.chomp)
        Décompte des 120 noms des pays :
          Commission : 116
          instance nationale : 4
          absent : 0
          erreur DNS : 0
          enregistrement refusé : 0
        Décompte des 2 noms « EU », en acceptation :
          Commission : 0
          instance nationale : 0
          absent : 2
      TALLY
    end
  end
end
