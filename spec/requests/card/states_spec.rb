require 'rails_helper'

RSpec.describe 'The waiting of the request card' do
  let(:exchange_id) { DemoContractStubs::ACCEPTED_EXCHANGE }
  let(:other_id) { 'aaaaaaaa-0000-4000-8000-000000000002' }

  before { register_portal }

  def read(tokens) = post(card_state_path, params: card_parameters(tokens: tokens))

  it 'reads each exchange under the call token sealed for it (OOTS-351 RG7)' do
    card_request
    stub_exchange_state(exchange_id, status: 'sent')

    read(exchange_id => card_call_token(exchange_id))

    expect(a_request(:get, %r{/api/v1/evidence_requests/#{exchange_id}})
      .with(headers: { 'Authorization' => "Bearer #{card_call_token(exchange_id)}" })).to have_been_made
    expect(response.body).to include('data-state="pending"', 'data-status="sent"')
  end

  it 'reads nothing under a token naming another exchange, nor its memory (OOTS-351 RG44)' do
    card_request(evidence_type_name: 'Diploma')

    read(exchange_id => card_call_token(other_id))

    expect(a_request(:get, %r{/api/v1/evidence_requests/})).not_to have_been_made
    expect(response.body).not_to include('Diploma')
  end

  # OOTS-394 CA1, RG4: the link names the document route, which the card
  # fetches under the call token of the exchange.
  it 'says the document received, and offers to open it while France holds it' do
    card_request
    stub_exchange_state(exchange_id, status: 'delivered', format: 'application/pdf',
      heldUntil: 1.hour.from_now.iso8601)

    read(exchange_id => card_call_token(exchange_id))

    expect(response.body).to include('Document récupéré avec succès', 'data-format="application/pdf"')
    link = response.parsed_body.at_css('a', text: 'Ouvrir le document')
    expect(link).to have_attributes(attributes: include('href' => have_attributes(value: api_held_evidence_path(exchange_id)),
      'data-action' => have_attributes(value: 'card-request#open'), 'target' => have_attributes(value: '_blank')))
  end

  it 'carries, hidden, the sentence for a document the card could not load' do
    card_request
    stub_exchange_state(exchange_id, status: 'delivered', format: 'application/pdf',
      heldUntil: 1.hour.from_now.iso8601)

    read(exchange_id => card_call_token(exchange_id))

    unloaded = response.parsed_body.at_css('[data-card-request-target="unloaded"]')
    expect(unloaded).to have_attributes(text: include("Le document n'a pas pu être chargé. Vous pouvez réessayer."),
      attributes: include('hidden'))
  end

  # A viewer opened on a `blob:` address names the file after the address.
  it 'offers to save it under the title of its type and the extension of its format' do
    card_request(combination: card_named(card_type(label: 'FR - Statut étudiant (MESRI) / attestation')))
    stub_exchange_state(exchange_id, status: 'delivered', format: 'application/pdf',
      heldUntil: 1.hour.from_now.iso8601)

    read(exchange_id => card_call_token(exchange_id))

    file_name = 'FR - Statut étudiant (MESRI) attestation.pdf'
    label = "Télécharger #{file_name}"

    link = response.parsed_body.at_css('a[download]')
    expect(link).to have_attributes(text: label, attributes: include(
      'href' => have_attributes(value: api_held_evidence_path(exchange_id)),
      'download' => have_attributes(value: file_name),
      'title' => have_attributes(value: label),
      'data-action' => have_attributes(value: 'card-request#download')
    ))
  end

  it 'offers to open and to save it in English (OOTS-394 CA1)' do
    card_request
    stub_exchange_state(exchange_id, status: 'delivered', format: 'application/json',
      heldUntil: 1.hour.from_now.iso8601)

    post(card_state_path, params: card_parameters(lang: 'en', tokens: { exchange_id => card_call_token(exchange_id) }))

    expect(response.parsed_body.at_css('a', text: 'Open the document')).to be_present
    label = match(/\ADownload .+\.json\z/)
    expect(response.parsed_body.at_css('a[download]')).to have_attributes(text: label, attributes: include(
      'download' => have_attributes(value: end_with('.json')),
      'title' => have_attributes(value: label)
    ))
  end

  # OOTS-394 CA2: past the term, the state no longer carries it.
  it 'says the document received, and offers no link once France no longer holds it' do
    card_request
    stub_exchange_state(exchange_id, status: 'delivered', format: 'application/pdf')

    read(exchange_id => card_call_token(exchange_id))

    expect(response.body).to include('Document récupéré avec succès')
    expect(response.body).not_to include('Ouvrir le document', 'Télécharger', "n'a pas pu être chargé")
  end

  it 'says the refusal in a sentence of its own, with the code, and sends nobody elsewhere (OOTS-351 RG33)' do
    card_request
    stub_exchange_state(exchange_id, status: 'failed', edmErrorCode: 'EDM:ERR:0008')

    read(exchange_id => card_call_token(exchange_id))

    text = response.parsed_body.text.squish
    expect(text).to include('Le document ne peut pas être fourni', "L'administration n'a pas pu envoyer le document.",
      'EDM:ERR:0008')
    expect(text).not_to include("Vous devrez l'obtenir autrement")
    expect(response.body).to include('data-issue="failed"')
  end

  it 'stops waiting past the deadline, counted from the request its memory dates (OOTS-351 RG26)' do
    card_request(created_at: 10.minutes.ago)
    stub_exchange_state(exchange_id, status: 'sent')

    read(exchange_id => card_call_token(exchange_id))

    expect(response.body).to include('Pas encore de réponse', 'data-issue="unavailable"', 'data-reason="gave_up_waiting"')
  end

  # OOTS-499 RG1: the frame sends an empty token where the portal's route gave none.
  it 'says a reading the portal gave no call token for, apart from one it could not read' do
    card_request

    read(exchange_id => '')
    expect(response.body).to include('data-issue="unavailable"', 'data-reason="token_route_failed"')

    read(exchange_id => card_call_token(other_id))
    expect(response.body).to include('data-issue="unavailable"', 'data-reason="exchange_unreadable"')
  end

  it 'asks the confirmation of a preview it has no link for' do
    card_request
    stub_exchange_state(exchange_id, status: 'preview_required')

    read(exchange_id => card_call_token(exchange_id))

    expect(response.body).to include(%(data-confirm="#{exchange_id}"))
  end

  it 'presents the departure page again while the user has not come back, and waits once back (OOTS-351 RG46)' do
    stub_exchange_state(exchange_id, status: 'preview_required')
    kept = card_request(preview_address: 'https://ap.example/preview', preview_method: 'GET',
      preview_descriptions: [{ 'language' => 'FR', 'text' => 'Votre diplôme' }])

    read(exchange_id => card_call_token(exchange_id))
    expect(response.body).to include('Votre diplôme', 'href="https://ap.example/preview"', 'target="_top"')

    kept.update!(returned_at: Time.current)
    read(exchange_id => card_call_token(exchange_id))
    expect(response.body).not_to include('href="https://ap.example/preview"')
  end

  # OOTS-498: the card opens on the deployment's country, and a request may go
  # to France.
  it 'names no place in the title of the departure page' do
    stub_exchange_state(exchange_id, status: 'preview_required')
    card_request(preview_address: 'https://ap.example/preview', preview_method: 'GET')

    titles = %w[fr en].map do |lang|
      post(card_state_path, params: card_parameters(tokens: { exchange_id => card_call_token(exchange_id) }, lang:))
      response.parsed_body.at_css('.fr-callout__title').text
    end

    expect(titles).to eq(['Votre document attend votre accord', 'Your document is waiting for your approval'])
  end

  it 'chooses the description in the language of the card, then English, then the first (OOTS-351 RG17)' do
    stub_exchange_state(exchange_id, status: 'preview_required')
    kept = card_request(preview_address: 'https://ap.example/preview', preview_method: 'GET')

    { [%w[DE Beschreibung], %w[FR Description]] => 'Description', [%w[DE Beschreibung], %w[EN English]] => 'English',
      [%w[DE Beschreibung]] => 'Beschreibung' }.each do |written, shown|
      kept.update!(preview_descriptions: written.map { |(language, text)| { 'language' => language, 'text' => text } })
      read(exchange_id => card_call_token(exchange_id))
      expect(response.parsed_body.at_css('.card-request__description').text).to eq(shown)
    end
  end

  it 'says the status alone once the memory has forgotten the exchange (OOTS-351 RG45)' do
    stub_exchange_state(exchange_id, status: 'deferred')

    read(exchange_id => card_call_token(exchange_id))

    expect(response.body).to include('Document annoncé pour plus tard', 'data-issue="deferred"')
  end

  it 'reloads the frame on the exchanges the zone follows, never on a fresh button' do
    card_request
    stub_exchange_state(exchange_id, status: 'sent')

    read(exchange_id => card_call_token(exchange_id))

    reload = response.parsed_body.css('a').pluck('href').find { |href| href.start_with?(card_path) }
    expect(Rack::Utils.parse_query(URI.parse(reload).query)).to include('exchange' => exchange_id)
  end

  describe 'a combination of two documents (OOTS-351 RG22)' do
    let(:second_id) { 'aaaaaaaa-0000-4000-8000-000000000002' }
    let(:named) { card_named(card_type, card_type(CardContractStubs::TRANSCRIPT, label: 'Transcript')) }

    it 'queues the second document while the first is not delivered' do
      card_request(combination: named)
      stub_exchange_state(exchange_id, status: 'sent')

      read(exchange_id => card_call_token(exchange_id))

      expect(response.parsed_body.css('[data-card-request-block]').pluck('data-state')).to eq(%w[pending queued])
    end

    it 'offers the second once the first is delivered, each exchange on its own type' do
      card_request(combination: named, created_at: 2.minutes.ago)
      card_request(second_id, combination: named, evidence_type_id: CardContractStubs::TRANSCRIPT, position: 2)
      stub_exchange_state(exchange_id, status: 'delivered')
      stub_exchange_state(second_id, status: 'sent')

      read(exchange_id => card_call_token(exchange_id), second_id => card_call_token(second_id))

      blocks = response.parsed_body.css('[data-card-request-block]')
      expect(blocks.map { |block| [block['data-exchange'], block['data-state']] })
        .to eq([[exchange_id, 'delivered'], [second_id, 'pending']])
    end

    # OOTS-394 CA3.
    it 'offers each document received its own link, to its own exchange' do
      card_request(combination: named, created_at: 2.minutes.ago)
      card_request(second_id, combination: named, evidence_type_id: CardContractStubs::TRANSCRIPT, position: 2)
      [exchange_id, second_id].each do |id|
        stub_exchange_state(id, status: 'delivered', heldUntil: 1.hour.from_now.iso8601)
      end

      read(exchange_id => card_call_token(exchange_id), second_id => card_call_token(second_id))

      links = response.parsed_body.css('[data-card-request-block]').map do |block|
        [block['data-exchange'], block.at_css('a[data-action="card-request#open"]')&.[]('href')]
      end
      expect(links).to eq([[exchange_id, api_held_evidence_path(exchange_id)], [second_id, api_held_evidence_path(second_id)]])
    end
  end

  it 'says one exchange the contract could not be reached for, and the others as they are' do
    other = 'aaaaaaaa-0000-4000-8000-000000000003'
    stub_request(:get, %r{/api/v1/evidence_requests/#{exchange_id}}).to_timeout
    stub_exchange_state(other, status: 'deferred')

    read(exchange_id => card_call_token(exchange_id), other => card_call_token(other))

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(%(data-exchange="#{exchange_id}"), 'data-status="deferred"')
  end
end
