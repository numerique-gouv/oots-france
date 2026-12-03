# The French service provider, which this deployment does not play.
#
# It publishes the keys that authenticate the beneficiary token it signs, takes
# delivery of the evidence, and serves as the return address. A small Rack app
# rather than a stub: the application really fetches its key set over HTTP, and
# really posts the evidence to it.
class FakeRequester
  # Kept from one run to the next, as a portal keeps its key: a fresh one at the
  # same address is a rotation, and the application forces a reading of the key
  # set for an unknown `kid` once a minute at most, so a second scenario or run
  # within that minute would be refused.
  SIGNING_KEY_FILE = Rails.root.join('tmp/fake_requester_signing_key.pem')
  SIGNING_KEY =
    if SIGNING_KEY_FILE.exist?
      OpenSSL::PKey::EC.new(SIGNING_KEY_FILE.read)
    else
      OpenSSL::PKey::EC.generate('prime256v1').tap { |key| SIGNING_KEY_FILE.write(key.to_pem) }
    end

  # What the last delivery carried: the bytes, and the two identifiers chapter
  # 4.4 §4.3.2 defines. Both are kept, because a fake that
  # took delivery of anything would prove only that a POST was made — and the
  # question these scenarios ask is whether a service provider can tell which of
  # its users this document answers.
  attr_reader :received_evidence, :received_delivery

  # The type the evidence was delivered under, which is the format the exchange
  # requested.
  attr_reader :received_media_type

  # What the user brought back to the page the portal named for resuming the
  # procedure (chapter 4.9 §5): the identifiers it resumes by.
  attr_reader :received_return

  def initialize
    @received_evidence = nil
    @received_delivery = nil
  end

  def start(port)
    @server = WEBrick::HTTPServer.new(
      Port: port, BindAddress: '0.0.0.0',
      Logger: WEBrick::Log.new(File::NULL), AccessLog: [],
    )
    mount
    @thread = Thread.new { @server.start }
    self
  end

  # `shutdown` returns before the socket is actually closed: without waiting for
  # the server thread, the next scenario is refused the port, and the failure
  # looks like a flake when it is perfectly deterministic.
  def stop
    @server&.shutdown
    @thread&.join(5)
  end

  # Encrypted for the key **read from the route**, never for one derived here.
  # Deriving it is exactly what let a broken key-publishing route go unnoticed:
  # the test never called it.
  #
  # A fresh one at each call: the contract spends a token on the call it
  # carries, and refuses it on the next.
  def beneficiary_token(oots_france_url, claims, requester_id:)
    key_set = JSON.parse(Faraday.get("#{oots_france_url}/auth/cles_publiques").body)
    published = JWT::JWK.new(key_set['keys'].find { |key| key['use'] == 'enc' })

    signed = JWT.encode(claims.merge(usable_once(oots_france_url, requester_id)),
      SIGNING_KEY, 'ES256', kid: JWT::JWK.new(SIGNING_KEY).export[:kid])

    JWE.encrypt(signed, published.verify_key, alg: 'RSA-OAEP-256', enc: 'A256GCM')
  end

  # The token the server of a service provider reads the state of its exchanges
  # under: signed with the same key, not encrypted, and narrowed to no exchange
  # — the other form the contract admits, which the demonstration does not use.
  def call_token(oots_france_url, requester_id:)
    JWT.encode({ 'iss' => requester_id, 'aud' => oots_france_url, 'exp' => Time.current.to_i + 240 },
      SIGNING_KEY, 'ES256', kid: JWT::JWK.new(SIGNING_KEY).export[:kid])
  end

  private

  def usable_once(oots_france_url, requester_id)
    { 'iss' => requester_id, 'aud' => oots_france_url, 'exp' => Time.current.to_i + 240, 'jti' => SecureRandom.uuid }
  end

  def mount
    @server.mount_proc('/auth/cles_publiques') do |_request, response|
      response['Content-Type'] = 'application/json'
      response.body = { keys: [JWT::JWK.new(SIGNING_KEY).export] }.to_json
    end

    @server.mount_proc('/oots/document') { |request, response| take_delivery(request, response) }

    @server.mount_proc('/oots/callback') do |request, response|
      @received_return = Rack::Utils.parse_nested_query(request.query_string.to_s)
      response.status = 200
    end
  end

  # Refused when it names no exchange, as a service provider with two users in
  # flight has to refuse it: nothing would tell it whose document this is.
  def take_delivery(request, response)
    delivery = Rack::Utils.parse_nested_query(request.query_string.to_s)

    return response.status = 400 if delivery['echange'].to_s.empty?

    @received_evidence = request.body
    @received_media_type = request.content_type
    @received_delivery = delivery
    response.status = 200
  end
end
