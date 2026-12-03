require 'rails_helper'

RSpec.describe Directories::EvidenceRequesters do
  subject(:directory) { described_class.new(data, demo_ids: %w[00000000000003 00000000000004]) }

  let(:data) do
    { '00000000000003' => { 'nom' => 'Université de démonstration', 'url' => 'http://web:3000/demo' },
      '00000000000009' => { 'nom' => 'Ancien requêteur', 'url' => 'https://ancien.example' } }
  end

  it 'resolves a SIRET registered in the database to its registration' do
    RequesterRegistration.register!(siret: '00000000000002', name: 'Mairie de test',
      jwks_url: 'https://mairie.example/cles', delivery_url: 'https://mairie.example/reception', procedures: { 'T1' => nil })

    expect(directory.find('00000000000002')).to have_attributes(
      name: 'Mairie de test', jwks_url: 'https://mairie.example/cles', delivery_url: 'https://mairie.example/reception',
      procedure_codes: ['T1'], type_id: IdentifierScheme::FRENCH,
    )
  end

  # RG23 of OOTS-345: the demonstration keeps its one address, under which the
  # keys and the delivery have fixed paths, and asks under every procedure.
  it 'resolves the demonstration from DONNEES_REQUETEURS' do
    expect(directory.find('00000000000003')).to have_attributes(
      name: 'Université de démonstration', jwks_url: 'http://web:3000/demo/auth/cles_publiques',
      delivery_url: 'http://web:3000/demo/oots/document', procedure_codes: ProcedureCode::ADMITTED,
      preview_exemptions: [],
    )
  end

  # CA23 of OOTS-345.
  it 'ignores any other SIRET DONNEES_REQUETEURS declares' do
    expect { directory.find('00000000000009') }.to raise_error(EvidenceRequesterNotFound, /00000000000009/)
  end

  it 'raises on a SIRET known nowhere' do
    expect { directory.find('00000000000005') }.to raise_error(EvidenceRequesterNotFound, /00000000000005/)
  end
end
