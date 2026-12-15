# The demonstration procedure played in a browser as a portal plays the request
# card: the documents page served under `localhost`, and the card framed from
# `127.0.0.1` — the origin `Demo::CardOrigin` derives from the deployment's own,
# on Capybara's server either way. Two origins for the browser, one application.
#
# The card's server calls the contract at `Settings.oots_france_url`, which is
# therefore that server too: the demand and the state are doubled at the HTTP
# boundary, and the resolution is left to reach this application, which answers
# it from the doubled directories.
module DemoCards
  CARD_FRAME = 'oots-request-card iframe'.freeze

  def demo_url = page.server.base_url.sub(Demo::CardOrigin::LOOP, Demo::CardOrigin::LOCAL)

  def browse_demo_under_localhost
    Capybara.app_host = demo_url
  end

  # After `stub_browser_france_connect`, which pins the deployment's address
  # elsewhere. Requesting opened: the card asks the contract, which answers
  # `501` on a deployment that keeps it shut — the default of CI, whose
  # environment sets no `EVIDENCE_REQUEST_ENABLED`.
  def serve_demo_under_localhost
    allow(Settings).to receive_messages(oots_france_url: demo_url, evidence_request_enabled?: true)
    Demo::Registrations.register!(**PublicAddress.demo_registration(Demo::Registrations.address))
  end

  def card_frames(**) = all(CARD_FRAME, **)

  # The card of one requirement, by its rank among those the page renders, or
  # the only one.
  def within_card(rank = nil, &)
    frames = card_frames(minimum: 1)
    within_frame(rank ? frames[rank] : frames.sole, &)
  end

  # Every card the page renders, waited for: each frame loaded on what its
  # requirement resolves to, or on the exchanges it resumes.
  def await_cards(count = nil)
    card_frames(**(count ? { count: } : { minimum: 1 })).each do |frame|
      within_frame(frame) do
        expect(page).to have_css('.requirement-card')
        expect(page).to have_no_css('[data-card-frame-target="resumed"]')
      end
    end
  end

  # What the page shows a reader, cards included: the frames are part of what
  # the user sees of the page, whatever origin they come from.
  def shown_text
    texts = [page.text]
    card_frames(wait: false).each { |frame| within_frame(frame) { texts << page.text } }
    texts.join("\n")
  rescue Capybara::ElementNotFound, Ferrum::NodeNotFoundError
    ''
  end

  # The references the beneficiary tokens sealed, by the exchange the contract
  # opened under each: what the state of that exchange hands back, which is how
  # the token route of the procedure learns which card opened it.
  def sealed_references = @sealed_references ||= Concurrent::Map.new

  def stub_evidence_request(status: 202, body: nil)
    answered_demand(stub_request(:post, "#{Settings.oots_france_url}#{DemoContractStubs::PATH}"),
      status:, body: body || accepted_body.to_json)
  end

  def stub_evidence_request_for(uuid, exchange_id)
    answered_demand(stub_request(:post, "#{Settings.oots_france_url}#{DemoContractStubs::PATH}")
      .with(body: hash_including('requirementId' => requirement_uri(uuid))),
      status: 202, body: { exchange: exchange_id, conversation: DemoContractStubs::ACCEPTED_CONVERSATION,
                           status: 'pending' }.to_json)
  end

  def stub_evidence_request_for_type(evidence_type_id, exchange_id, status: 202, error: nil)
    body = status == 202 ? { exchange: exchange_id, conversation: DemoContractStubs::ACCEPTED_CONVERSATION, status: 'pending' } : { error: error }

    answered_demand(stub_request(:post, "#{Settings.oots_france_url}#{DemoContractStubs::PATH}")
      .with(body: hash_including('evidenceTypeId' => evidence_type_id)), status:, body: body.to_json)
  end

  def stub_exchange_state(exchange_id = accepted_body.fetch(:exchange), http_status: 200, **state)
    references = sealed_references
    stub_request(:get, "#{Settings.oots_france_url}#{DemoContractStubs::PATH}/#{exchange_id}").to_return do
      { status: http_status, headers: { 'Content-Type' => 'application/json' },
        body: { exchange: exchange_id, conversation: accepted_body.fetch(:conversation),
                reference: references[exchange_id] }.compact.merge(state).to_json }
    end
  end

  private

  def answered_demand(stub, status:, body:)
    references = sealed_references
    key = oots_france_key
    stub.to_return do |request|
      exchange_id = JSON.parse(body)['exchange']
      references[exchange_id] = sealed_reference(request, key) if exchange_id
      { status:, body:, headers: { 'Content-Type' => 'application/json' } }
    end
  end

  # Nothing where the demand carries no token this key opens: a scenario about
  # the refusal of a token, or a portal that encrypts for another key.
  def sealed_reference(request, key)
    token = request.headers['Authorization'].to_s.delete_prefix('Bearer ')
    JWT.decode(JWE.decrypt(token, key), nil, false).first['reference']
  rescue JWE::DecodeError, JWE::InvalidData, JWT::DecodeError, ArgumentError, OpenSSL::PKey::PKeyError
    nil
  end
end

World(DemoCards)

After { Capybara.app_host = nil }
