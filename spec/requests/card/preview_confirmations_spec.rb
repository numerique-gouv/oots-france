require 'rails_helper'

RSpec.describe 'The confirmation of a preview by the request card' do
  let(:exchange_id) { DemoContractStubs::ACCEPTED_EXCHANGE }

  before do
    register_portal
    stub_exchange_state(exchange_id, statut: 'preview_required',
      descriptionPrevisualisation: [{ langue: 'FR', texte: 'Votre diplôme' }])
  end

  def confirm(**params)
    post card_preview_confirmation_path,
      params: card_parameters(echange: exchange_id, jetons: { exchange_id => card_call_token(exchange_id) }, **params)
  end

  it 'confirms with the answers its memory keeps, back to the portal’s page naming the exchange (OOTS-351 RG19, RG46)' do
    card_request(provider_classifications: { 'q-1' => 'Sorbonne' })
    confirmation = stub_preview_confirmation(exchange_id)

    confirm(jeton: 'jeton-du-portail')

    expect(confirmation.with do |request|
      JSON.parse(request.body) == { 'adresseRetour' => "#{CardContractStubs::PORTAL_PAGE}&oots_echange=#{exchange_id}",
                                    'classificationFournisseur' => { 'q-1' => 'Sorbonne' } }
    end).to have_been_made
    expect(Card::Request.find_by!(exchange_id:)).to have_attributes(preview_address: 'https://ap.example/preview',
      preview_descriptions: [{ 'language' => 'FR', 'text' => 'Votre diplôme' }])
  end

  it 'names every exchange of the combination in the return address (OOTS-351 RG19)' do
    first = 'aaaaaaaa-0000-4000-8000-000000000009'
    card_request(first, evidence_type_id: CardContractStubs::TRANSCRIPT, created_at: 1.minute.ago)
    card_request
    stub_exchange_state(first, statut: 'delivered')
    confirmation = stub_preview_confirmation(exchange_id)

    post card_preview_confirmation_path, params: card_parameters(echange: exchange_id, jeton: 'jeton-du-portail',
      jetons: { first => card_call_token(first), exchange_id => card_call_token(exchange_id) })

    expect(confirmation.with do |request|
      JSON.parse(request.body)['adresseRetour'].end_with?("oots_echange=#{first}+#{exchange_id}")
    end).to have_been_made
  end

  it 'says the preview failed where the contract refuses the confirmation (OOTS-351 RG25)' do
    card_request
    stub_preview_confirmation(exchange_id, status: 409)

    confirm(jeton: 'jeton-du-portail')

    expect(response.parsed_body.text.squish).to include('La prévisualisation a échoué', 'Redemander le document')
  end

  it 'confirms nothing without a token from the portal' do
    card_request
    confirmation = stub_preview_confirmation(exchange_id)

    confirm

    expect(confirmation).not_to have_been_made
  end

  it 'confirms nothing for an exchange that no longer awaits it' do
    card_request
    stub_exchange_state(exchange_id, statut: 'delivered')
    confirmation = stub_preview_confirmation(exchange_id)

    confirm(jeton: 'jeton-du-portail')

    expect(confirmation).not_to have_been_made
  end

  it 'confirms nothing for an exchange the card does not follow' do
    card_request
    stub_exchange_state('aaaaaaaa-0000-4000-8000-000000000099', statut: 'sent')
    confirmation = stub_preview_confirmation(exchange_id)

    post card_preview_confirmation_path, params: card_parameters(echange: exchange_id, jeton: 'jeton-du-portail',
      jetons: { 'aaaaaaaa-0000-4000-8000-000000000099' => card_call_token('aaaaaaaa-0000-4000-8000-000000000099') })

    expect(confirmation).not_to have_been_made
  end

  it 'confirms once, however often it is asked' do
    card_request
    confirmation = stub_preview_confirmation(exchange_id)

    2.times { confirm(jeton: 'jeton-du-portail') }

    expect(confirmation).to have_been_made.once
  end
end
