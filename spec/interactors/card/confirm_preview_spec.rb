require 'rails_helper'

# The contract, called in the process, writes the exchange log on the
# connection that holds the lock of the card's memory: a refusal must not roll
# it back. Outside a transaction of the suite, where a rollback shows.
RSpec.describe Card::ConfirmPreview do
  self.use_transactional_tests = false

  let(:contract) { instance_double(RequesterContract) }
  let(:request) { card_request }

  after { [AuditEvent, Card::Request].each(&:delete_all) }

  def confirm
    described_class.call(request:, token: 'jeton', resume_location: 'https://demarche.exemple.fr/pieces',
      state: Demo::ContractAnswer.new(status: 200), requester_contract: contract)
  end

  it 'keeps what the contract journalled when it refuses the confirmation' do
    allow(contract).to receive(:confirm_preview) do
      create(:audit_event)
      Demo::ContractAnswer.new(status: 422, payload: { 'error' => 'refusée' })
    end

    expect(confirm).to be_failure
    expect(AuditEvent.count).to eq(1)
  end

  it 'keeps it when the contract raises' do
    allow(contract).to receive(:confirm_preview) do
      create(:audit_event)
      raise DemoContractError, 'panne'
    end

    expect(confirm.error[:errors]).to eq(['panne'])
    expect(AuditEvent.count).to eq(1)
  end
end
