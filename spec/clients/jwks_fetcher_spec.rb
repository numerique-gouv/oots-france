require 'rails_helper'
require 'webrick/https'

RSpec.describe JwksFetcher do
  include ActiveSupport::Testing::TimeHelpers

  subject(:fetcher) { described_class.new }

  let(:url) { 'https://fournisseur.example/jwks' }
  let(:old_key) { JWT::JWK.new(OpenSSL::PKey::EC.generate('prime256v1')) }
  let(:new_key) { JWT::JWK.new(OpenSSL::PKey::EC.generate('prime256v1')) }

  # Production's store: its `unless_exist` ignores expiry, which the MemoryStore's
  # does not, so only this one shows a marker that would never lapse.
  before { allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::FileStore.new(Dir.mktmpdir)) }

  def publish(url, *keys, status: 200)
    stub_request(:get, url).to_return(status:, body: { keys: keys.map(&:export) }.to_json)
  end

  def kids(set) = set.map { |key| key[:kid] }

  it 'reads the address when nothing is held' do
    publish(url, old_key)

    expect(kids(fetcher.call(url))).to eq([old_key.kid])
    expect(a_request(:get, url)).to have_been_made.once
  end

  it 'gives up on an address after ten seconds, opening as answering' do
    allow(Faraday).to receive(:new).and_call_original
    publish(url, old_key)

    fetcher.call(url)

    expect(Faraday).to have_received(:new).with(request: { open_timeout: 10, timeout: 10 })
  end

  # OOTS-404, RG7, RG9: only the body of a `2XX` is a key set, and nothing
  # unreadable is held.
  it 'refuses a redirection, even one whose body is a key set, and holds nothing' do
    stub_request(:get, url).to_return({ status: 302, body: { keys: [old_key.export] }.to_json },
      { status: 200, body: { keys: [new_key.export] }.to_json })

    expect { fetcher.call(url) }.to raise_error(RedirectionError)
    expect(kids(fetcher.call(url))).to eq([new_key.kid])
  end

  it 'raises on a body that is not JSON, and holds nothing' do
    stub_request(:get, url).to_return({ status: 200, body: '<html>Maintenance</html>' },
      { status: 200, body: { keys: [old_key.export] }.to_json })

    expect { fetcher.call(url) }.to raise_error(JSON::ParserError)
    expect(kids(fetcher.call(url))).to eq([old_key.kid])
  end

  it 'raises on an address that does not answer, and holds nothing' do
    stub_request(:get, url).to_timeout

    expect { fetcher.call(url) }.to raise_error(Faraday::Error)
    expect(Rails.cache.exist?("jwks/#{url}")).to be(false)
  end

  # OOTS-466: whatever the address, the reading is bounded in size and in
  # duration, and an abandoned reading holds nothing.
  describe 'a reading abandoned' do
    let(:too_large) { 'a' * (described_class::MAX_KEY_SET_SIZE + 1) }

    # A fetcher whose clock reads these instants in turn.
    def timed(*instants) = described_class.new.tap { allow(it).to receive(:monotonic).and_return(*instants) }

    def hold_to_public_host
      allow(PublicHost).to receive(:addresses).with('fournisseur.example').and_return(['93.184.215.14'])
    end

    [false, true].each do |public_hosts_only|
      context(public_hosts_only ? 'held to a public host' : 'at an address the environment declares') do
        before { hold_to_public_host if public_hosts_only }

        # CA1, CA3.
        it 'abandons a key set larger than the ceiling, and says so' do
          stub_request(:get, url).to_return(status: 200, body: too_large)

          expect { fetcher.call(url, public_hosts_only:) }
            .to raise_error(AbandonedReadingError, 'le jeu de clés dépasse 1000000 octets, la lecture est interrompue')
        end

        # CA2, CA3.
        it 'abandons a reading that lasts more than the timeout, and says so' do
          publish(url, old_key)

          expect { timed(0.0, 5.0, 11.0).call(url, public_hosts_only:) }
            .to raise_error(AbandonedReadingError, 'la lecture du jeu de clés dépasse 10 s, elle est interrompue')
        end
      end
    end

    it 'reads a key set received within the timeout' do
      publish(url, old_key)

      expect(kids(timed(0.0, 1.0, 9.0).call(url))).to eq([old_key.kid])
    end

    it 'tries no further address once the timeout is past' do
      allow(PublicHost).to receive(:addresses).with('fournisseur.example').and_return(['93.184.215.14', '8.8.8.8'])
      stub_request(:get, url).to_raise(Errno::ECONNREFUSED).then
        .to_return(status: 200, body: { keys: [old_key.export] }.to_json)

      expect { timed(0.0, 1.0, 11.0).call(url, public_hosts_only: true) }.to raise_error(AbandonedReadingError)
      expect(a_request(:get, url)).to have_been_made.once
    end

    it 'reads a key set of exactly the ceiling' do
      set = { keys: [old_key.export] }.to_json
      stub_request(:get, url).to_return(status: 200, body: set.sub(/\}\z/, "#{' ' * (described_class::MAX_KEY_SET_SIZE - set.bytesize)}}"))

      expect(kids(fetcher.call(url))).to eq([old_key.kid])
    end

    it 'refuses an error status on its status, whatever the size of its body' do
      stub_request(:get, url).to_return(status: 503, body: too_large)

      expect { fetcher.call(url) }.to raise_error(Faraday::ServerError)
    end

    # CA4.
    it 'holds nothing, the next reading calling the address again' do
      stub_request(:get, url).to_return({ status: 200, body: too_large },
        { status: 200, body: { keys: [old_key.export] }.to_json })

      expect { fetcher.call(url) }.to raise_error(AbandonedReadingError)
      expect(kids(fetcher.call(url))).to eq([old_key.kid])
      expect(a_request(:get, url)).to have_been_made.twice
    end
  end

  # The body arriving in several chunks, as a server sending it drop by drop
  # does: the size counted is the whole received, the duration the whole reading.
  describe 'a reading received in chunks' do
    let(:chunks) { Array.new(3) { 'a' * 400_000 } }

    before { WebMock.allow_net_connect! }

    after { WebMock.disable_net_connect! }

    def chunked_server
      WEBrick::HTTPServer.new(BindAddress: '127.0.0.1', Port: 0, Logger: WEBrick::Log.new(File::NULL), AccessLog: [])
        .tap do |server|
          server.mount_proc('/jwks') do |_, response|
            response.chunked = true
            response.body = proc { |out| chunks.each { out.write(it) } }
          end
        end
    end

    def serving
      server = chunked_server
      thread = Thread.new { server.start }
      yield "http://127.0.0.1:#{server.config[:Port]}/jwks"
    ensure
      server&.shutdown
      thread&.join
    end

    it 'abandons a body whose chunks together exceed the ceiling' do
      serving { |address| expect { fetcher.call(address) }.to raise_error(AbandonedReadingError, /dépasse 1000000 octets/) }
    end

    it 'abandons a body whose chunks each come in time but together too late' do
      chunks.replace(Array.new(3) { 'a' })
      timed_fetcher = described_class.new
      allow(timed_fetcher).to receive(:monotonic).and_return(0.0, 0.0, 4.0, 8.0, 12.0)

      serving { |address| expect { timed_fetcher.call(address) }.to raise_error(AbandonedReadingError, /dépasse 10 s/) }
    end
  end

  describe 'a forced reading' do
    before do
      publish(url, old_key)
      fetcher.call(url)
      publish(url, new_key)
    end

    it 'reads the address again and returns the key just published' do
      expect(kids(fetcher.call(url, force: true))).to eq([new_key.kid])
      expect(a_request(:get, url)).to have_been_made.twice
    end

    it 'happens once a minute at most, the set held being returned meanwhile' do
      fetcher.call(url, force: true)

      sets = Array.new(10) { fetcher.call(url, force: true) }

      expect(sets.map { |set| kids(set) }.uniq).to eq([[new_key.kid]])
      expect(a_request(:get, url)).to have_been_made.twice

      travel(61.seconds) { fetcher.call(url, force: true) }

      expect(a_request(:get, url)).to have_been_made.times(3)
    end

    it 'counts a reading that failed' do
      publish(url, status: 500)

      expect { fetcher.call(url, force: true) }.to raise_error(Faraday::ServerError)
      expect(kids(fetcher.call(url, force: true))).to eq([old_key.kid])
      expect(a_request(:get, url)).to have_been_made.twice
    end

    it 'is not spent by an ordinary reading' do
      travel(described_class::CACHE_DURATION + 1.second) do
        fetcher.call(url)
        publish(url, old_key)

        expect(kids(fetcher.call(url, force: true))).to eq([old_key.kid])
      end
      expect(a_request(:get, url)).to have_been_made.times(3)
    end

    it 'is limited per address' do
      other = 'https://autre.example/jwks'
      publish(other, old_key)
      fetcher.call(other)
      fetcher.call(url, force: true)

      fetcher.call(other, force: true)

      expect(a_request(:get, other)).to have_been_made.twice
    end
  end

  # OOTS-426 RG24, CA21: five readings arriving at the expiry, the first of
  # which reads the set again while the others serve the expired one.
  describe 'the expiry of the set held' do
    let(:release) { Queue.new }
    let(:asked) { Queue.new }

    before do
      publish(url, old_key)
      fetcher.call(url)
      readings = 0
      stub_request(:get, url).to_return do
        readings += 1
        asked << readings
        release.pop if readings == 1
        { body: { keys: [new_key.export] }.to_json }
      end
    end

    after { release << true }

    def in_thread(force: false) = Thread.new { kids(described_class.new.call(url, force:)) }

    def settled(thread) = thread.join(5)&.value

    it 'serves the expired set to the others while one request reads it again' do
      travel(described_class::CACHE_DURATION + 1.second) do
        refreshing = in_thread
        asked.pop

        others = Array.new(4) { in_thread }.map { |thread| settled(thread) }
        release << true

        expect(others).to all(eq([old_key.kid]))
        expect(settled(refreshing)).to eq([new_key.kid])
      end
    end

    it 'still reads a key just published at once, the reading at the expiry under way' do
      travel(described_class::CACHE_DURATION + 1.second) do
        refreshing = in_thread
        asked.pop

        expect(settled(in_thread(force: true))).to eq([new_key.kid])
        release << true
        settled(refreshing)
      end
    end
  end

  # OOTS-401: the key set address of a registration a service provider amends
  # itself is called only on a public host, at the address verified.
  describe 'a reading held to a public host' do
    let(:public_address) { '93.184.215.14' }
    let(:pinned) { [] }

    before do
      allow(Net::HTTP).to receive(:new).and_wrap_original { |original, *args| original.call(*args).tap { pinned << it } }
    end

    def read = fetcher.call(url, public_hosts_only: true)

    # CA9: the address joined is the one verified, the name resolved once.
    it 'connects to the address verified, without resolving the name again' do
      allow(PublicHost).to receive(:addresses).and_return([public_address], ['127.0.0.1'])
      publish(url, old_key)

      expect(kids(read)).to eq([old_key.kid])
      expect(PublicHost).to have_received(:addresses).with('fournisseur.example').once
      expect(pinned.map(&:ipaddr)).to eq([public_address])
    end

    # As `Net::HTTP` tries each address of a name.
    it 'connects to the next address verified where one does not answer' do
      allow(PublicHost).to receive(:addresses).with('fournisseur.example').and_return([public_address, '8.8.8.8'])
      stub_request(:get, url).to_raise(Errno::ECONNREFUSED).then
        .to_return(status: 200, body: { keys: [old_key.export] }.to_json)

      expect(kids(read)).to eq([old_key.kid])
      expect(pinned.map(&:ipaddr)).to eq([public_address, '8.8.8.8'])
    end

    # CA8.
    it 'opens no connection to a name that resolves to an internal address, and says so' do
      allow(PublicHost).to receive(:addresses).with('fournisseur.example').and_return(['127.0.0.1'])
      publish(url, old_key)

      expect { read }.to raise_error(InternalHostError,
        "l'adresse des clés que l'inscription déclare désigne un hôte interne (fournisseur.example)")
      expect(a_request(:get, url)).not_to have_been_made
      expect(Rails.cache.exist?("jwks/#{url}")).to be(false)
    end

    # CA10.
    it 'opens no connection to a name one of whose addresses is internal' do
      allow(PublicHost).to receive(:addresses).with('fournisseur.example').and_return([public_address, '10.0.0.5'])
      publish(url, old_key)

      expect { read }.to raise_error(InternalHostError)
      expect(a_request(:get, url)).not_to have_been_made
    end

    # CA12: a redirection is not followed, whatever its target.
    it 'does not call the address a redirection names' do
      allow(PublicHost).to receive(:addresses).with('fournisseur.example').and_return([public_address])
      stub_request(:get, url).to_return(status: 302, headers: { 'Location' => 'https://127.0.0.1/' })

      expect { read }.to raise_error(RedirectionError)
      expect(a_request(:get, 'https://127.0.0.1/')).not_to have_been_made
    end

    # RG13: an address the environment declares is neither resolved nor pinned.
    it 'leaves an ordinary reading alone' do
      allow(PublicHost).to receive(:addresses)
      publish(url, old_key)

      fetcher.call(url)

      expect(PublicHost).not_to have_received(:addresses)
      expect(pinned.map(&:ipaddr)).to eq([nil])
    end
  end

  # CA11: pinned to an address, the connection still checks the certificate
  # against the name — the witness being a TLS server on the loopback, which
  # this example alone holds public.
  describe 'the certificate of a reading held to a public host' do
    let(:authority_key) { OpenSSL::PKey::EC.generate('prime256v1') }
    let(:authority) { certificate('OOTS-401 test authority', authority_key) }
    let(:directory) { Dir.mktmpdir }

    before do
      allow(PublicHost).to receive(:addresses).with('cles.example').and_return(['127.0.0.1'])
      allow(SpecialAddressRegistry).to receive(:internal?).and_return(false)
      File.write(File.join(directory, 'authority.pem'), authority.to_pem)
      WebMock.allow_net_connect!
    end

    after do
      WebMock.disable_net_connect!
      FileUtils.remove_entry(directory)
    end

    def blank_certificate(name, key, issuer)
      OpenSSL::X509::Certificate.new.tap do |cert|
        cert.subject = OpenSSL::X509::Name.parse("/CN=#{name}")
        cert.issuer = issuer&.subject || cert.subject
        cert.public_key = key
        valid_for_the_example(cert)
      end
    end

    def valid_for_the_example(cert)
      cert.version = 2
      cert.serial = SecureRandom.random_number(2**64)
      cert.not_before = 1.minute.ago
      cert.not_after = 1.hour.from_now
    end

    # Self-signed for the authority; signed by it for a server, naming its host.
    def certificate(name, key, issuer: nil)
      cert = blank_certificate(name, key, issuer)
      extensions = OpenSSL::X509::ExtensionFactory.new(issuer || cert, cert)
      cert.add_extension(extensions.create_extension('basicConstraints', issuer ? 'CA:FALSE' : 'CA:TRUE', true))
      cert.add_extension(extensions.create_extension('subjectAltName', "DNS:#{name}")) if issuer
      cert.sign(issuer ? authority_key : key, 'SHA256')
    end

    def server_for(name)
      key = OpenSSL::PKey::EC.generate('prime256v1')
      WEBrick::HTTPServer.new(
        BindAddress: '127.0.0.1', Port: 0, Logger: WEBrick::Log.new(File::NULL), AccessLog: [],
        SSLEnable: true, SSLCertificate: certificate(name, key, issuer: authority), SSLPrivateKey: key,
      ).tap { |server| server.mount_proc('/jwks') { |_, response| response.body = { keys: [old_key.export] }.to_json } }
    end

    def serving(name)
      server = server_for(name)
      thread = Thread.new { server.start }
      yield "https://cles.example:#{server.config[:Port]}/jwks"
    ensure
      server&.shutdown
      thread&.join
    end

    def read(url)
      previous = ENV.fetch('SSL_CERT_FILE', nil)
      ENV['SSL_CERT_FILE'] = File.join(directory, 'authority.pem')
      fetcher.call(url, public_hosts_only: true)
    ensure
      ENV['SSL_CERT_FILE'] = previous
    end

    it 'reads a server whose certificate names the host of the address' do
      serving('cles.example') { |url| expect(kids(read(url))).to eq([old_key.kid]) }
    end

    it 'refuses a server whose certificate names another host' do
      serving('autre.example') { |url| expect { read(url) }.to raise_error(Faraday::SSLError, /hostname mismatch/) }
    end
  end
end
