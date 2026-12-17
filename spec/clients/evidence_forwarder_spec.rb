require 'rails_helper'

RSpec.describe EvidenceForwarder do
  subject(:forwarder) { described_class.new }

  let(:requester) do
    EvidenceRequester.french(id: '00000000000002', name: 'Requêteur', delivery_url: 'https://fournisseur.example/oots/document')
  end
  let(:exchange) { create(:exchange) }
  let(:evidence) { MimePart.new(mime_type: EvidenceType::PDF, content_id: 'cid:justificatif', content: "%PDF-1.4\nfake".b) }

  before { stub_request(:post, %r{https://fournisseur\.example/oots/document}).to_return(status: 200) }

  it 'posts the evidence to the delivery address the requester registered' do
    forwarder.deliver(evidence, requester, exchange)

    expect(a_request(:post, %r{https://fournisseur\.example/oots/document})
      .with(body: evidence.content, headers: { 'Content-Type' => EvidenceType::PDF })).to have_been_made
  end

  # Under the type the response declared for the part, which is the format the
  # exchange requested: the portal saves what it receives, and reads the type
  # to know what that is.
  it 'sends the evidence under the type it arrived with' do
    json = MimePart.new(mime_type: 'application/json', content_id: 'cid:justificatif', content: '{"statut":"inscrit"}')

    forwarder.deliver(json, requester, exchange)

    expect(a_request(:post, %r{https://fournisseur\.example/oots/document})
      .with(body: json.content, headers: { 'Content-Type' => 'application/json' })).to have_been_made
  end

  # Chapter 4.4 §4.3.2: an `ExchangeId` that « correlate[s] all messages
  # belonging to a single Evidence Request-Response exchange », and a
  # `ConversationId` whose messages « MUST relate to that user ». Both, because
  # a service provider leading two users at once places a delivery on neither
  # without them — and under the names
  # `GET /api/v1/evidence_requests/:exchange` answers, so that one vocabulary reaches a caller.
  it 'carries the two identifiers the receiver correlates on' do
    forwarder.deliver(evidence, requester, exchange)

    expect(a_request(:post, 'https://fournisseur.example/oots/document')
      .with(query: { exchange: exchange.exchange_id, conversation: exchange.conversation_id }))
      .to have_been_made
  end

  # The body is the evidence and nothing else: the receiver saves it to a file, and a
  # JSON envelope would have it unpack a serialised byte array first.
  it 'sends the evidence as its own bytes, wrapped in nothing' do
    forwarder.deliver(evidence, requester, exchange)

    expect(a_request(:post, %r{https://fournisseur\.example/oots/document})
      .with { |request| request.body == evidence.content }).to have_been_made
  end

  # OOTS-370: the gateway erased the message as it handed it over, so a
  # delivery lost to a passing failure would be evidence lost.
  describe 'a delivery a passing failure interrupts' do
    let(:address) { %r{https://fournisseur\.example/oots/document} }

    # CA3, RG2.
    [502, 503, 504].each do |status|
      it "tries again a service provider answering #{status}" do
        stub_request(:post, address).to_return({ status: }, { status: 201 })

        expect(forwarder.deliver(evidence, requester, exchange).status).to eq(201)
        expect(a_request(:post, address)).to have_been_made.twice
      end
    end

    it 'does not try again a service provider answering 500, which may have kept the evidence' do
      stub_request(:post, address).to_return(status: 500)

      expect { forwarder.deliver(evidence, requester, exchange) }.to raise_error(Faraday::ServerError)
      expect(a_request(:post, address)).to have_been_made.once
    end

    it 'gives up after two more attempts, with the last answer' do
      stub_request(:post, address).to_return(status: 502)

      expect { forwarder.deliver(evidence, requester, exchange) }.to raise_error(Faraday::ServerError)
      expect(a_request(:post, address)).to have_been_made.times(3)
    end

    # OOTS-403: the address is the service provider's own, and may carry a
    # secret in its path or its query.
    it 'says a refusal by the host and the status, under the class Faraday gave it' do
      stub_request(:post, address).to_return(status: 404)

      expect { forwarder.deliver(evidence, requester, exchange) }.to raise_error(
        an_instance_of(Faraday::ResourceNotFound)
          .and(having_attributes(message: "l'adresse de réception, sur fournisseur.example, a répondu 404", response_status: 404,
            cause: nil)),
      )
    end

    # CA4: any other refusal is the service provider's answer, not a failure.
    it 'does not try again a service provider answering 404' do
      stub_request(:post, address).to_return(status: 404)

      expect { forwarder.deliver(evidence, requester, exchange) }.to raise_error(Faraday::ResourceNotFound)
      expect(a_request(:post, address)).to have_been_made.once
    end

    # RG1: a connection cut on the way got no answer either.
    it 'tries again a connection reset on the way' do
      stub_request(:post, address).to_raise(Errno::ECONNRESET).then.to_return(status: 201)

      forwarder.deliver(evidence, requester, exchange)

      expect(a_request(:post, address)).to have_been_made.twice
    end

    # CA5, RG3: followed, `Retry-After` would hold the worker past the
    # delivery reservation.
    it 'waits half a second, whatever Retry-After asks' do
      attempts = []
      stub_request(:post, address).to_return do
        attempts << Process.clock_gettime(Process::CLOCK_MONOTONIC)
        attempts.one? ? { status: 503, headers: { 'Retry-After' => '600' } } : { status: 201 }
      end

      forwarder.deliver(evidence, requester, exchange)

      expect(attempts.last - attempts.first).to be_between(0.5, 2)
    end

    # CA10, RG7.
    it 'gives each attempt ten seconds to connect and ten to be answered' do
      allow(Faraday).to receive(:new).and_call_original

      forwarder.deliver(evidence, requester, exchange)

      expect(Faraday).to have_received(:new).with(request: { open_timeout: 10, timeout: 10 })
    end

    # OOTS-390, CA12 and CA14: the exchange, never the whole address, which is
    # the service provider's own.
    describe 'the trace of a retry' do
      before { allow(Rails.logger).to receive(:warn) }

      it 'writes the exchange, the attempt and the status that interrupted the one before' do
        stub_request(:post, address).to_return({ status: 503 }, { status: 201 })

        forwarder.deliver(evidence, requester, exchange)

        expect(Rails.logger).to have_received(:warn).once.with(LogLine.t('clients.evidence_forwarder.retrying',
          exchange_id: exchange.exchange_id, attempt: 2, cause: 503))
      end

      it 'writes the cause of a connection reset on the way' do
        stub_request(:post, address).to_raise(Errno::ECONNRESET).then.to_return(status: 201)

        forwarder.deliver(evidence, requester, exchange)

        expect(Rails.logger).to have_received(:warn).once.with(a_string_including('Connection reset'))
      end

      it 'writes nothing for a delivery taken the first time' do
        stub_request(:post, address).to_return(status: 201)

        forwarder.deliver(evidence, requester, exchange)

        expect(Rails.logger).not_to have_received(:warn)
      end
    end

    # CA12, RG9: every attempt gone to the end of its connection, writing and
    # reading delays, and the waits between them, stay within the reservation
    # that keeps a second worker off the same delivery.
    it 'ends within the delivery reservation' do
      reservation = Exchange::DELIVERY_LEASE
      policy = described_class::RETRY

      delays_per_attempt = 3 # connecting, writing, reading
      attempts = (policy[:max] + 1) * delays_per_attempt * described_class::TIMEOUT
      waits = (0...policy[:max]).sum { |retry_index| policy[:interval] * (policy[:backoff_factor]**retry_index) }
      longest = attempts + waits

      expect(longest.seconds).to be < reservation
    end
  end

  describe 'the signature of the delivery' do
    subject(:forwarder) { described_class.new(signature: DeliverySignature.new(clock:)) }

    let(:clock) { instance_double(Clock, now: Time.zone.parse('2026-12-03T10:00:00Z')) }
    let(:published) { PublicKeySet.new(Settings.delivery_signing_key_jwk, use: PublicKeySet::SIGNATURE).public_key }

    let(:sent) { [] }

    before do
      stub_request(:post, %r{https://fournisseur\.example/oots/document}).to_return do |request|
        sent << request
        { status: 200 }
      end
    end

    def signature_sent = sent.sole.headers.fetch('Oots-Signature')

    def verified(token = signature_sent)
      JWT.decode(token, nil, true, algorithms: ['ES256'], jwks: JWT::JWK::Set.new([published]))
    end

    # CA1 and CA4 of OOTS-346: an ES256 JWS, naming by `kid` the key
    # `/auth/public_keys` publishes under `use: sig`.
    it 'signs in ES256 with the published signing key, naming it' do
      forwarder.deliver(evidence, requester, exchange)

      _, header = verified

      expect(header).to include('alg' => 'ES256', 'kid' => published['kid'])
    end

    # CA2: the two identifiers of the address, the instant, and the digest of
    # the body, so that a body changed on the way no longer matches.
    it 'signs the exchange, the instant and the digest of the body' do
      forwarder.deliver(evidence, requester, exchange)

      payload, = verified

      expect(payload).to eq(
        'exchange' => exchange.exchange_id, 'conversation' => exchange.conversation_id,
        'digest' => OpenSSL::Digest::SHA256.hexdigest(evidence.content), 'iat' => clock.now.to_i,
      )
    end

    # CA7 and CA8: the reference travels if and only if the exchange has one.
    it 'signs the reference the service provider gave' do
      exchange.update!(reference: 'dossier-42')

      forwarder.deliver(evidence, requester, exchange)

      expect(verified.first).to include('reference' => 'dossier-42')
    end

    it 'refuses to verify under another key' do
      forwarder.deliver(evidence, requester, exchange)

      other = JWT::JWK.new(OpenSSL::PKey::EC.generate('prime256v1'), kid: published['kid']).export

      expect { JWT.decode(signature_sent, nil, true, algorithms: ['ES256'], jwks: JWT::JWK::Set.new([other])) }
        .to raise_error(JWT::VerificationError)
    end
  end

  # OOTS-401: the delivery address of a registration a service provider amends
  # itself is called only on a public host, at the address verified.
  describe 'a delivery held to a public host' do
    let(:public_address) { '93.184.215.14' }
    let(:address) { %r{\Ahttps://fournisseur\.example/oots/document} }
    let(:pinned) { [] }
    let(:requester) do
      EvidenceRequester.french(id: '00000000000002', name: 'Requêteur', public_hosts_only: true,
        delivery_url: 'https://fournisseur.example/oots/document?cle=secrete')
    end

    before do
      allow(Net::HTTP).to receive(:new).and_wrap_original { |original, *args| original.call(*args).tap { pinned << it } }
    end

    # RG5: a retry joins the address verified, without resolving the name again.
    it 'posts to the address verified, and tries it again there' do
      allow(PublicHost).to receive(:addresses).and_return([public_address], ['127.0.0.1'])
      stub_request(:post, address).to_return({ status: 503 }, { status: 201 })

      expect(forwarder.deliver(evidence, requester, exchange).status).to eq(201)
      expect(PublicHost).to have_received(:addresses).with('fournisseur.example').once
      expect(pinned.map(&:ipaddr)).to eq([public_address, public_address])
    end

    # As `Net::HTTP` tries each address of a name, once the retries of one are spent.
    it 'posts to the next address verified where one does not answer' do
      allow(PublicHost).to receive(:addresses).with('fournisseur.example').and_return([public_address, '8.8.8.8'])
      stub_request(:post, address).to_raise(Errno::ECONNREFUSED).times(3).then.to_return(status: 201)

      expect(forwarder.deliver(evidence, requester, exchange).status).to eq(201)
      expect(pinned.map(&:ipaddr)).to eq(([public_address] * 3) + ['8.8.8.8'])
    end

    # CA14, RG11: the host alone, neither the path nor the query.
    it 'posts nothing to a host that resolves to an internal address, and names the host alone' do
      allow(PublicHost).to receive(:addresses).with('fournisseur.example').and_return(['10.0.0.5'])

      expect { forwarder.deliver(evidence, requester, exchange) }.to raise_error(InternalHostError) { |error|
        expect(error.message)
          .to eq("l'hôte de l'adresse de réception, fournisseur.example, est interne : aucune remise n'est tentée")
      }
      expect(a_request(:post, address)).not_to have_been_made
      expect(PublicHost).to have_received(:addresses).once
    end

    # As a connection that got no answer is tried again: OOTS-370, RG1.
    it 'resolves a name that did not resolve again, then posts to the address verified' do
      allow(Kernel).to receive(:sleep)
      resolutions = 0
      allow(PublicHost).to receive(:addresses) { (resolutions += 1) == 1 ? raise(SocketError, 'getaddrinfo') : [public_address] }
      stub_request(:post, address).to_return(status: 201)

      expect(forwarder.deliver(evidence, requester, exchange).status).to eq(201)
      expect(pinned.map(&:ipaddr)).to eq([public_address])
    end

    it 'gives up on a name after two more resolutions, naming its host as a connection would' do
      allow(Kernel).to receive(:sleep)
      allow(PublicHost).to receive(:addresses).and_raise(SocketError, 'getaddrinfo')

      expect { forwarder.deliver(evidence, requester, exchange) }
        .to raise_error(Faraday::ConnectionFailed, 'Failed to open TCP connection to fournisseur.example:443 (getaddrinfo)')
      expect(PublicHost).to have_received(:addresses).exactly(3).times
      expect(a_request(:post, address)).not_to have_been_made
    end

    # CA13: a redirection is not followed, whatever its target; OOTS-404, it is
    # a refusal, and not tried again.
    it 'refuses a redirection, without calling the address it names' do
      allow(PublicHost).to receive(:addresses).with('fournisseur.example').and_return([public_address])
      stub_request(:post, address).to_return(status: 302, headers: { 'Location' => 'https://127.0.0.1/' })

      expect { forwarder.deliver(evidence, requester, exchange) }
        .to raise_error(RedirectionError) { |error| expect(error.response_status).to eq(302) }
      expect(a_request(:post, address)).to have_been_made.once
      expect(a_request(:any, /127\.0\.0\.1/)).not_to have_been_made
    end

    # CA17, RG13: the demonstration's address, which the environment declares.
    it 'leaves alone a requester the environment declares, on a host of the stack' do
      allow(Settings).to receive(:oots_france_url).and_return('https://oots.example.fr')
      allow(PublicHost).to receive(:addresses)
      demo = EvidenceRequester.french(id: '00000000000001', name: 'Démonstration', delivery_url: 'http://web:3000/demo')
      stub_request(:post, %r{\Ahttp://web:3000/demo}).to_return(status: 201)

      forwarder.deliver(evidence, demo, exchange)

      expect(a_request(:post, %r{\Ahttp://web:3000/demo})).to have_been_made
      expect(PublicHost).not_to have_received(:addresses)
      expect(pinned.map(&:ipaddr)).to eq([nil])
    end
  end
end
