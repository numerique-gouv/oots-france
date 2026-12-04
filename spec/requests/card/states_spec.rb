require 'rails_helper'

RSpec.describe 'The waiting of the request card' do
  let(:exchange_id) { DemoContractStubs::ACCEPTED_EXCHANGE }
  let(:other_id) { 'aaaaaaaa-0000-4000-8000-000000000002' }

  before { register_portal }

  def read(tokens) = post(card_state_path, params: card_parameters(jetons: tokens))

  it 'reads each exchange under the call token sealed for it (RG7)' do
    card_request
    stub_exchange_state(exchange_id, statut: 'sent')

    read(exchange_id => card_call_token(exchange_id))

    expect(a_request(:get, %r{/api/v1/demandes/#{exchange_id}})
      .with(headers: { 'Authorization' => "Bearer #{card_call_token(exchange_id)}" })).to have_been_made
    expect(response.body).to include('data-state="pending"', 'data-status="sent"')
  end

  it 'reads nothing under a token naming another exchange, nor its memory (RG44)' do
    card_request(evidence_type_name: 'Diploma')

    read(exchange_id => card_call_token(other_id))

    expect(a_request(:get, %r{/api/v1/demandes/})).not_to have_been_made
    expect(response.body).not_to include('Diploma')
  end

  it 'says the document received, and offers no link to it (RG28)' do
    card_request
    stub_exchange_state(exchange_id, statut: 'delivered', format: 'application/pdf')

    read(exchange_id => card_call_token(exchange_id))

    expect(response.body).to include('Document récupéré avec succès', 'data-format="application/pdf"')
    expect(response.body).not_to include('Ouvrir le document')
  end

  it 'says the refusal in a sentence of its own, with the code, and sends nobody elsewhere (RG33)' do
    card_request
    stub_exchange_state(exchange_id, statut: 'failed', codeErreur: 'EDM:ERR:0008')

    read(exchange_id => card_call_token(exchange_id))

    text = response.parsed_body.text.squish
    expect(text).to include('Le document ne peut pas être fourni', "L'administration n'a pas pu envoyer le document.",
      'EDM:ERR:0008')
    expect(text).not_to include("Vous devrez l'obtenir autrement")
    expect(response.body).to include('data-issue="failed"')
  end

  it 'stops waiting past the deadline, counted from the request its memory dates (RG26)' do
    card_request(created_at: 10.minutes.ago)
    stub_exchange_state(exchange_id, statut: 'sent')

    read(exchange_id => card_call_token(exchange_id))

    expect(response.body).to include('Pas encore de réponse', 'data-issue="indisponible"')
  end

  it 'asks the confirmation of a preview it has no link for' do
    card_request
    stub_exchange_state(exchange_id, statut: 'preview_required')

    read(exchange_id => card_call_token(exchange_id))

    expect(response.body).to include(%(data-confirm="#{exchange_id}"))
  end

  it 'presents the departure page again while the user has not come back, and waits once back (RG46)' do
    stub_exchange_state(exchange_id, statut: 'preview_required')
    kept = card_request(preview_address: 'https://ap.example/preview', preview_method: 'GET',
      preview_descriptions: [{ 'language' => 'FR', 'text' => 'Votre diplôme' }])

    read(exchange_id => card_call_token(exchange_id))
    expect(response.body).to include('Votre diplôme', 'href="https://ap.example/preview"', 'target="_top"')

    kept.update!(returned_at: Time.current)
    read(exchange_id => card_call_token(exchange_id))
    expect(response.body).not_to include('href="https://ap.example/preview"')
  end

  it 'chooses the description in the language of the card, then English, then the first (RG17)' do
    stub_exchange_state(exchange_id, statut: 'preview_required')
    kept = card_request(preview_address: 'https://ap.example/preview', preview_method: 'GET')

    { [%w[DE Beschreibung], %w[FR Description]] => 'Description', [%w[DE Beschreibung], %w[EN English]] => 'English',
      [%w[DE Beschreibung]] => 'Beschreibung' }.each do |written, shown|
      kept.update!(preview_descriptions: written.map { |(language, text)| { 'language' => language, 'text' => text } })
      read(exchange_id => card_call_token(exchange_id))
      expect(response.parsed_body.at_css('.demo-request__description').text).to eq(shown)
    end
  end

  it 'says the status alone once the memory has forgotten the exchange (RG45)' do
    stub_exchange_state(exchange_id, statut: 'deferred')

    read(exchange_id => card_call_token(exchange_id))

    expect(response.body).to include('Document annoncé pour plus tard', 'data-issue="deferred"')
  end
end
