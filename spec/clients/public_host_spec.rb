require 'rails_helper'

RSpec.describe PublicHost do
  subject(:public_host) { described_class.new }

  let(:refusal) { 'clients.jwks_fetcher.internal_host' }

  describe '#internal?' do
    it 'holds internal a name that resolves to an internal address' do
      allow(described_class).to receive(:addresses).with('interne.example').and_return(['10.0.0.5'])

      expect(public_host.internal?('https://interne.example/cles')).to be(true)
    end

    # RG6 of OOTS-401.
    it 'holds internal a name one of whose addresses is internal' do
      allow(described_class).to receive(:addresses).with('mixte.example').and_return(['93.184.215.14', '192.168.1.10'])

      expect(public_host.internal?('https://mixte.example/cles')).to be(true)
    end

    it 'holds public a name whose addresses are all public' do
      allow(described_class).to receive(:addresses).with('public.example').and_return(['93.184.215.14', '2001:4860::8888'])

      expect(public_host.internal?('https://public.example/cles')).to be(false)
    end

    it 'does not hold internal a name that does not resolve' do
      allow(described_class).to receive(:addresses).with('absent.example').and_raise(SocketError)

      expect(public_host.internal?('https://absent.example/cles')).to be(false)
    end

    # The resolver of `Net::HTTP` itself, unheld: `2130706433` is `127.0.0.1`.
    it 'reads a host written as a number as the connection would' do
      expect(public_host.internal?('https://2130706433/cles')).to be(true)
    end
  end

  describe '#verified_addresses' do
    it 'returns the addresses of a name whose addresses are all public, in the order resolved' do
      allow(described_class).to receive(:addresses).with('public.example').and_return(['93.184.215.14', '8.8.8.8'])

      expect(public_host.verified_addresses('https://public.example/cles', refusal:)).to eq(['93.184.215.14', '8.8.8.8'])
    end

    it 'refuses a name one of whose addresses is internal, saying the host' do
      allow(described_class).to receive(:addresses).with('mixte.example').and_return(['93.184.215.14', '127.0.0.1'])

      expect { public_host.verified_addresses('https://mixte.example/cles', refusal:) }
        .to raise_error(InternalHostError, /hôte interne \(mixte\.example\)/)
    end

    it 'fails as a connection would on a name that does not resolve' do
      allow(described_class).to receive(:addresses).with('absent.example').and_raise(SocketError, 'getaddrinfo')

      expect { public_host.verified_addresses('https://absent.example/cles', refusal:) }
        .to raise_error(Faraday::ConnectionFailed, 'Failed to open TCP connection to absent.example:443 (getaddrinfo)')
    end
  end

  describe '.first_answering' do
    let(:refused) { Faraday::ConnectionFailed.new('refused') }

    it 'answers what the first address that connects answers' do
      tried = []

      answer = described_class.first_answering(%w[a b c]) do |address|
        tried << address
        address == 'a' ? raise(refused) : address
      end

      expect([answer, tried]).to eq(['b', %w[a b]])
    end

    it 'raises the last failure when no address connects' do
      expect { described_class.first_answering(%w[a b]) { |address| raise Faraday::ConnectionFailed, address } }
        .to raise_error(Faraday::ConnectionFailed, 'b')
    end

    it 'tries no other address after a failure that is not a connection' do
      tried = []

      expect {
        described_class.first_answering(%w[a b]) do |address|
          tried << address
          raise Faraday::TimeoutError
        end
      }
        .to raise_error(Faraday::TimeoutError)
      expect(tried).to eq(%w[a])
    end
  end
end
