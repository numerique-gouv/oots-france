require 'rails_helper'

RSpec.describe Demo::ConfirmPreview do
  subject(:result) do
    described_class.call(request:, state:, identity:, resume_location:, requester_id: '00000000000003',
      confirmation_client: client, token_writer:)
  end

  let(:request) { registered_request }
  let(:identity) { Demo::UserIdentity.new(family_name: 'Sørensen') }
  let(:resume_location) { 'http://localhost:3000/admin/demo/v2.0/T1/documents' }
  let(:token_writer) { instance_double(Demo::BeneficiaryTokenWriter, call: 'un-jeton-chiffré') }
  let(:client) { instance_double(Demo::PreviewConfirmationClient, confirm: confirmation) }
  let(:descriptions) { [{ 'langue' => 'DE', 'texte' => 'Vorschau' }, { 'langue' => 'EN', 'texte' => 'Preview' }] }
  let(:state) do
    Demo::ContractAnswer.new(status: 200, payload: { 'statut' => 'preview_required',
                                                     'descriptionPrevisualisation' => descriptions })
  end
  let(:confirmation) do
    Demo::ContractAnswer.new(status: 202, payload: {
      'statut' => 'pending', 'adressePrevisualisation' => 'https://ap.example/preview?x=1',
      'methodePrevisualisation' => 'GET',
    })
  end

  it 'confirms with a token sealed from the identity and the return address it was given' do
    result

    expect(token_writer).to have_received(:call).with(identity, requester_id: '00000000000003')
    expect(client).to have_received(:confirm).with(exchange_id: request.exchange_id,
      token: 'un-jeton-chiffré', resume_location:, provider_classifications: {})
  end

  context 'when the request answered questions of the Data Service Directory' do
    let(:request) { registered_request(provider_classifications: { '1254f10f-406e-4f28-b1ba-d107b93fa264' => 'TC03' }) }

    it 'gives the answers again' do
      result

      expect(client).to have_received(:confirm)
        .with(hash_including(provider_classifications: { '1254f10f-406e-4f28-b1ba-d107b93fa264' => 'TC03' }))
    end
  end

  it 'keeps the link the confirmation answered' do
    result

    expect(request.reload).to have_attributes(preview_address: 'https://ap.example/preview?x=1',
      preview_method: 'GET', preview_body: nil)
  end

  # Chapter 4.9 §5: the launch page is « customized to the user's language
  # choice », which may change after the confirmation — and the contract no
  # longer publishes the descriptions once it is made.
  it 'keeps every description the correspondent wrote, in the order it wrote them' do
    result

    expect(request.reload.preview_descriptions).to eq(
      [{ 'language' => 'DE', 'text' => 'Vorschau' }, { 'language' => 'EN', 'text' => 'Preview' }],
    )
  end

  # A second confirmation receives `409`: the link kept says one was made.
  it 'confirms nothing a second time' do
    request.update!(preview_address: 'https://ap.example/preview')

    result

    expect(client).not_to have_received(:confirm)
  end

  context 'when the contract refuses the confirmation' do
    let(:confirmation) { Demo::ContractAnswer.new(status: 422, payload: { 'erreur' => 'adresse refusée' }) }

    it 'fails with what the contract said, and keeps nothing' do
      expect(result.error).to eq(key: :demo_preview_unconfirmed, errors: ['adresse refusée'])
      expect(request.reload.preview_address).to be_nil
    end
  end

  context 'when the beneficiary token cannot be sealed' do
    before { allow(token_writer).to receive(:call).and_raise(UnusableKeySetError, 'jeu de clés illisible') }

    it 'fails without asking the contract, and keeps nothing' do
      expect(result.error).to eq(key: :demo_preview_unconfirmed, errors: ['jeu de clés illisible'])
      expect(client).not_to have_received(:confirm)
      expect(request.reload.preview_address).to be_nil
    end
  end

  context 'when the contract does not answer' do
    before { allow(client).to receive(:confirm).and_raise(DemoContractError, 'injoignable') }

    it 'fails with the outage' do
      expect(result.error).to eq(key: :demo_preview_unconfirmed, errors: ['injoignable'])
    end
  end
end
