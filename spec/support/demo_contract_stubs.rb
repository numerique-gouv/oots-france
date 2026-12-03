# The contract of `POST /api/v1/demandes` as the demonstration
# procedure meets it — from the outside, over HTTP, exactly as the server of a
# French service provider meets it.
#
# Stubbed at the HTTP boundary and not at `Demo::EvidenceRequestClient`: what
# these examples are about is that the procedure goes through the contract at
# all, and a double standing in for the client would prove only that a method
# was called.
module DemoContractStubs
  PATH = '/api/v1/demandes'.freeze

  ACCEPTED_EXCHANGE = 'aaaaaaaa-0000-4000-8000-000000000001'.freeze
  ACCEPTED_CONVERSATION = 'bbbbbbbb-0000-4000-8000-000000000001'.freeze

  # The journey and the requirement a row of the register carries when the
  # example is about what happens to the document rather than about which zone
  # follows which request.
  REGISTERED_JOURNEY = 'cccccccc-0000-4000-8000-000000000001'.freeze
  REGISTERED_REQUIREMENT = '00000000-0000-0000-0000-000000000000'.freeze

  # The key this deployment publishes for a requester to encrypt a beneficiary
  # token with, and which the procedure has to read rather than derive.
  def oots_france_key = @oots_france_key ||= OpenSSL::PKey::RSA.generate(2048)

  # Both keys the route publishes, the one the delivery is signed with first: a
  # reader that took the first key rather than the one under `use: enc` would
  # encrypt for a key that opens nothing.
  def stub_oots_france_public_keys
    keys = PublicKeySet.document(
      PublicKeySet.new(Settings.delivery_signing_key_jwk, use: PublicKeySet::SIGNATURE),
      PublicKeySet.new(JWT::JWK.new(oots_france_key).export),
    )

    stub_request(:get, "#{Settings.oots_france_url}/auth/cles_publiques")
      .to_return(body: keys.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  def stub_evidence_request(status: 202, body: nil)
    stub_request(:post, "#{Settings.oots_france_url}#{PATH}")
      .to_return(status:, body: body || accepted_body.to_json,
        headers: { 'Content-Type' => 'application/json' })
  end

  # The address the Semantic Repository publishes a requirement under, which is
  # what travels in `idExigence`.
  def requirement_uri(uuid) = "https://sr.acc.oots.tech.ec.europa.eu/requirements/#{uuid}"

  # The contract answering one requirement in particular. Registered after the
  # general double so that WebMock prefers it: a different exchange per
  # requirement is what makes two clicks two exchanges rather than one read
  # twice.
  def stub_evidence_request_for(uuid, exchange_id)
    stub_request(:post, "#{Settings.oots_france_url}#{PATH}")
      .with(body: hash_including('idExigence' => requirement_uri(uuid)))
      .to_return(status: 202, headers: { 'Content-Type' => 'application/json' },
        body: { echange: exchange_id, conversation: ACCEPTED_CONVERSATION, statut: 'pending' }.to_json)
  end

  # The contract answering one evidence type in particular, the way the one
  # above answers one requirement: the types of a combination leave in a
  # request each, and each opens its own exchange — or is refused, with the
  # status and the message given.
  def stub_evidence_request_for_type(evidence_type_id, exchange_id, status: 202, error: nil)
    body = status == 202 ? { echange: exchange_id, conversation: ACCEPTED_CONVERSATION, statut: 'pending' } : { erreur: error }

    stub_request(:post, "#{Settings.oots_france_url}#{PATH}")
      .with(body: hash_including('idTypeJustificatif' => evidence_type_id))
      .to_return(status:, headers: { 'Content-Type' => 'application/json' }, body: body.to_json)
  end

  # The other half of the same contract: `GET /api/v1/demandes/:echange`, which the
  # zone of the documents page reads the state of its exchange from. Stubbed at the HTTP
  # boundary for the reason above — the point is that the procedure asks the
  # contract, not that a method was called.
  def stub_exchange_state(exchange_id = accepted_body.fetch(:echange), status: 200, **state)
    stub_request(:get, "#{Settings.oots_france_url}#{PATH}/#{exchange_id}")
      .to_return(status:,
        body: { echange: exchange_id, conversation: accepted_body.fetch(:conversation) }.merge(state).to_json,
        headers: { 'Content-Type' => 'application/json' })
  end

  # The contract taking a confirmation, and answering the link to present as
  # `ExchangeState` writes it.
  def stub_preview_confirmation(exchange_id = accepted_body.fetch(:echange), status: 202, **link)
    stub_request(:post, "#{Settings.oots_france_url}#{PATH}/#{exchange_id}/previsualisation")
      .to_return(status:,
        body: { echange: exchange_id, conversation: accepted_body.fetch(:conversation), statut: 'pending',
                adressePrevisualisation: 'https://ap.example/preview', methodePrevisualisation: 'GET' }
            .merge(link).to_json,
        headers: { 'Content-Type' => 'application/json' })
  end

  # A reading of the state under a call token of `iss`, narrowed to the
  # exchange read: what `have_been_made` is asked of.
  def state_read_under(iss, exchange_id = ACCEPTED_EXCHANGE)
    a_request(:get, "#{Settings.oots_france_url}#{PATH}/#{exchange_id}").with do |request|
      token = request.headers['Authorization'].to_s.delete_prefix('Bearer ')
      JWT.decode(token, nil, false).first.slice('iss', 'echange') == { 'iss' => iss, 'echange' => exchange_id }
    end
  end

  def accepted_body
    { echange: ACCEPTED_EXCHANGE, conversation: ACCEPTED_CONVERSATION, statut: 'pending' }
  end

  # The demands the contract has received, in the order they were made. Read off
  # WebMock's own registry: a scenario played in a browser cannot reach for
  # `a_request(...)` and `have_been_made`, `hash_including` being both WebMock's
  # and rspec-mocks' where the two share a World.
  def contract_demands
    WebMock::RequestRegistry.instance.requested_signatures.hash.keys
      .select { |signature| signature.method == :post && signature.uri.path == PATH }
  end

  # What one call to the contract carried, read back as the route reads it.
  def demand_body(demand) = JSON.parse(demand.body.to_s)

  # The conversation each call to the contract named, in the order they were
  # made. Read off the demands rather than compared to a constant: the journey
  # mints the conversation, so what matters of two clicks is whether they named
  # the same one, never which value it took.
  def conversations_asked
    contract_demands.map { |demand| demand_body(demand)['idConversation'] }
  end

  # The token a call carried in its header, and the claims inside it, opened
  # with the key the stubs above publish for this deployment.
  def demand_token(demand = contract_demands.last) = demand.headers['Authorization'].to_s.delete_prefix('Bearer ')

  def demand_claims(demand = contract_demands.last)
    JWT.decode(JWE.decrypt(demand_token(demand), oots_france_key), nil, false).first
  end

  # What the last call to the contract carried, read back as the route reads it.
  # The last and not the first: the examples about the conversation of chapter
  # 4.4 make two calls and ask what the second one said.
  def evidence_request_query
    contract_demands.last&.then { |demand| demand_body(demand) } || {}
  end

  # The register the procedure keeps of what it asked for, and which a delivery
  # is placed against. Written as `Demo::RequestEvidence` writes it: the
  # identifiers of the exchange, the journey that clicked, the requirement it
  # clicked under, the country it asked and the line it asked in, the evidence
  # arriving later or not at all.
  #
  # The journey stands for a session no delivery ever meets — a document is
  # placed on the exchange it names, and the register is what says that exchange
  # is one of the known.
  def registered_request(exchange_id = ACCEPTED_EXCHANGE, **attributes)
    Demo::Request.create!(exchange_id:, conversation_id: ACCEPTED_CONVERSATION,
      journey_id: REGISTERED_JOURNEY, requirement_uuid: REGISTERED_REQUIREMENT, country_code: 'FR',
      specification: EdmSpecification::V2_0, procedure_code: 'T1', **attributes)
  end
end
