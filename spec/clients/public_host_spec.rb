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

  describe '#connect' do
    let(:url) { 'https://public.example/cles' }

    before { stub_request(:get, url).to_return(status: 200, body: 'cles') }

    def opened_connections
      [].tap do |opened|
        allow(Net::HTTP).to receive(:new).and_wrap_original { |original, *arguments| original.call(*arguments).tap { |http| opened << http } }
      end
    end

    # CA1: no connection opens towards a host that has one internal address.
    it 'refuses a name one of whose addresses is internal, saying the host, and opens nothing' do
      allow(described_class).to receive(:addresses).with('mixte.example').and_return(['93.184.215.14', '192.168.1.10'])
      allow(Net::HTTP).to receive(:new).and_call_original

      expect { public_host.connect('https://mixte.example/cles', refusal:, timeout: 10) { |connection| connection.get('https://mixte.example/cles') } }
        .to raise_error(InternalHostError, /hôte interne \(mixte\.example\)/)
      expect(Net::HTTP).not_to have_received(:new)
    end

    # CA1: the name resolved once, each connection pinned to a verified address.
    it 'joins the next verified address where the first refuses the connection, resolving the name once' do
      allow(described_class).to receive(:addresses).with('public.example').and_return(['93.184.215.14', '8.8.8.8'])
      pinned = opened_connections
      tried = []

      body = public_host.connect(url, refusal:, timeout: 10) do |connection|
        response = connection.get(url)
        tried << pinned.last.ipaddr
        raise Faraday::ConnectionFailed, 'refused' if tried.one?

        response.body
      end

      expect([body, tried]).to eq(['cles', ['93.184.215.14', '8.8.8.8']])
      expect(described_class).to have_received(:addresses).once
    end

    it 'gives each connection the timeout asked, to open as to be answered' do
      allow(described_class).to receive(:addresses).and_return(['93.184.215.14'])

      options = public_host.connect(url, refusal:, timeout: 7) { |connection| connection.options.to_h }

      expect(options).to include(open_timeout: 7, timeout: 7)
    end

    it 'applies the middleware it is handed' do
      allow(described_class).to receive(:addresses).and_return(['93.184.215.14'])
      stub_request(:get, url).to_return(status: 503)

      expect {
        public_host.connect(url, refusal:, timeout: 10, middleware: ->(builder) { builder.response :raise_error }) do |connection|
          connection.get(url)
        end
      }
        .to raise_error(Faraday::ServerError)
    end

    it 'raises the last failure when no address connects' do
      allow(described_class).to receive(:addresses).and_return(%w[93.184.215.14 8.8.8.8])
      tried = 0

      expect { public_host.connect(url, refusal:, timeout: 10) { raise Faraday::ConnectionFailed, (tried += 1).to_s } }
        .to raise_error(Faraday::ConnectionFailed, '2')
    end

    it 'tries no other address after a failure that is not a connection' do
      allow(described_class).to receive(:addresses).and_return(%w[93.184.215.14 8.8.8.8])
      tried = 0

      expect {
        public_host.connect(url, refusal:, timeout: 10) do
          tried += 1
          raise Faraday::TimeoutError
        end
      }
        .to raise_error(Faraday::TimeoutError)
      expect(tried).to eq(1)
    end

    it 'fails as a connection would on a name that does not resolve' do
      allow(described_class).to receive(:addresses).with('absent.example').and_raise(SocketError, 'getaddrinfo')

      expect { public_host.connect('https://absent.example/cles', refusal:, timeout: 10) { :connected } }
        .to raise_error(Faraday::ConnectionFailed, 'Failed to open TCP connection to absent.example:443 (getaddrinfo)')
    end

    it 'resolves a name again for as long as unresolved says so' do
      calls = 0
      allow(described_class).to receive(:addresses).with('public.example') do
        (calls += 1) == 1 ? raise(SocketError) : ['93.184.215.14']
      end
      asked = []
      unresolved = lambda { |error, failures|
        asked << [error.class, failures]
        true
      }

      body = public_host.connect(url, refusal:, timeout: 10, unresolved:) { |connection| connection.get(url).body }

      expect([body, asked]).to eq(['cles', [[Faraday::ConnectionFailed, 0]]])
    end

    it 'lets the failure of a name rise once unresolved says no more' do
      allow(described_class).to receive(:addresses).and_raise(SocketError)
      unresolved = ->(_error, failures) { failures < 2 }

      expect { public_host.connect(url, refusal:, timeout: 10, unresolved:) { :connected } }
        .to raise_error(Faraday::ConnectionFailed)
      expect(described_class).to have_received(:addresses).exactly(3).times
    end

    it 'neither resolves nor pins without verify' do
      allow(described_class).to receive(:addresses)
      pinned = opened_connections

      public_host.connect(url, refusal:, timeout: 10, verify: false) { |connection| connection.get(url) }

      expect(described_class).not_to have_received(:addresses)
      expect(pinned.map(&:ipaddr)).to eq([nil])
    end
  end
end
