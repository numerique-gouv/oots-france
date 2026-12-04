require 'rails_helper'

RSpec.describe RequesterRegistration do
  let(:registration) do
    { siret: '12345678901234', name: 'Mairie de test', jwks_url: 'https://mairie.example/cles',
      delivery_url: 'https://mairie.example/reception', origins: ['https://demarche.mairie.example'] }
  end

  describe '.register!' do
    it 'registers the procedures it carries, and the exemption each declares' do
      registered = described_class.register!(**registration, procedures: { 'T1' => nil, '00' => 'Essai du système' })

      expect(registered.to_evidence_requester).to have_attributes(
        id: '12345678901234', name: 'Mairie de test', type_id: IdentifierScheme::FRENCH,
        jwks_url: 'https://mairie.example/cles', delivery_url: 'https://mairie.example/reception',
        procedure_codes: contain_exactly('T1', '00'), preview_exemptions: ['00'],
      )
    end

    # CA22 of OOTS-345.
    {
      'a SIRET of thirteen digits' => { siret: '1234567890123' },
      'a key set URL in http' => { jwks_url: 'http://mairie.example/cles' },
      'a delivery URL that is no address' => { delivery_url: 'reception' },
      'an origin with a path' => { origins: ['https://demarche.exemple.fr/candidature'] },
      'an origin in http' => { origins: ['http://demarche.exemple.fr'] },
    }.each do |what, changed|
      it "refuses #{what}" do
        allow(Settings).to receive(:oots_france_url).and_return('https://oots.example.fr')

        expect { described_class.register!(**registration, **changed) }.to raise_error(ActiveRecord::RecordInvalid)
      end
    end

    # CA1 of OOTS-357: without a delivery address, the provider withdraws.
    [nil, '', '  '].each do |absent|
      it "registers without a delivery address given as #{absent.inspect}" do
        registered = described_class.register!(**registration, delivery_url: absent)

        expect(registered.reload.delivery_url).to be_nil
        expect(registered.to_evidence_requester.delivery_url).to be_nil
      end
    end

    it 'refuses a SIRET already registered' do
      described_class.register!(**registration)

      expect { described_class.register!(**registration) }.to raise_error(ActiveRecord::RecordInvalid)
    end

    it 'refuses a code R-EDM-REQ-C003 would refuse' do
      expect { described_class.register!(**registration, procedures: { 'Z9' => nil }) }
        .to raise_error(ActiveRecord::RecordInvalid)
    end

    it 'refuses an exemption declared without its legal basis' do
      expect { described_class.register!(**registration, procedures: { 'T1' => ' ' }) }
        .to raise_error(ActiveRecord::RecordInvalid)
    end

    # Where this deployment itself runs without TLS: the local loop and CI.
    it 'admits http where this deployment runs in http' do
      allow(Settings).to receive(:oots_france_url).and_return('http://web:3000')

      expect(described_class.register!(**registration, jwks_url: 'http://web:4000/cles')).to be_persisted
    end
  end

  describe '#replace_procedures!' do
    it 'replaces what the registration carried' do
      registered = described_class.register!(**registration, procedures: { 'T1' => nil })

      registered.replace_procedures!('R1' => 'Décret de test')

      expect(described_class.find_by!(siret: registration[:siret]).to_evidence_requester)
        .to have_attributes(procedure_codes: ['R1'], preview_exemptions: ['R1'])
    end
  end

  describe '.withdraw' do
    it 'removes the registration and its procedures' do
      described_class.register!(**registration, procedures: { 'T1' => nil })

      described_class.withdraw(registration[:siret])

      expect([described_class.count, RequesterRegistration::Procedure.count]).to eq([0, 0])
    end
  end
end
