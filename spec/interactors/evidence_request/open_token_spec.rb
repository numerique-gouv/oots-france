require 'rails_helper'

RSpec.describe EvidenceRequest::OpenToken do
  let(:requester) { build(:evidence_requester) }
  let(:token_opener) { instance_double(BeneficiaryToken) }

  def open = described_class.call(token: 'un-jeton', token_opener:)

  it 'names the requester, the beneficiary and the token' do
    beneficiary = build(:natural_person)
    allow(token_opener).to receive(:open).with('un-jeton').and_return(BeneficiaryToken::Opened.new(
      requester:, beneficiary:, jti: 'jeton-1', expires_at: Time.zone.parse('2026-12-02T10:04:00Z'),
      reference: 'dossier-42', fake_france_connect: true,
    ))

    expect(open).to have_attributes(requester:, beneficiary:, token_id: 'jeton-1', reference: 'dossier-42',
      fake_france_connect: true)
  end

  it 'says an iss nobody registered as an unknown requester' do
    allow(token_opener).to receive(:open).and_raise(EvidenceRequesterNotFound, 'inconnu')

    expect(open.error).to include(key: :unknown_requester, errors: ['inconnu'])
  end

  it 'says any other refusal as an invalid token' do
    allow(token_opener).to receive(:open).and_raise(InvalidTokenError, 'expiré')

    expect(open.error).to include(key: :invalid_token, errors: ['expiré'])
  end
end
