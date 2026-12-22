require 'rails_helper'

RSpec.describe Directories::EvidenceRequesters do
  subject(:directory) { described_class.new }

  it 'resolves a SIRET registered in the database to its registration' do
    RequesterRegistration.register!(siret: '00000000000002', name: 'Mairie de test',
      jwks_url: 'https://mairie.example/cles', delivery_url: 'https://mairie.example/reception', procedures: { 'T1' => nil })

    expect(directory.find('00000000000002')).to have_attributes(
      name: 'Mairie de test', jwks_url: 'https://mairie.example/cles', delivery_url: 'https://mairie.example/reception',
      procedure_codes: ['T1'], type_id: IdentifierScheme::FRENCH,
    )
  end

  # OOTS-395 RG7: the demonstration is a registration like any other.
  it 'resolves the demonstration from its registration' do
    Demo::Registrations.register!(**PublicAddress.demo_registration(Demo::Registrations.address))

    expect(directory.find('00000000000003')).to have_attributes(
      name: 'Université de démonstration', procedure_codes: match_array(ProcedureCode::ADMITTED), preview_exemptions: [],
    )
  end

  it 'raises on a SIRET known nowhere' do
    expect { directory.find('00000000000005') }.to raise_error(EvidenceRequesterNotFound, /00000000000005/)
  end

  # OOTS-500 RG1, RG2, RG5.
  it 'resolves the test requester outside production, carrying its own keys' do
    expect(directory.find(TestRequester::ID)).to have_attributes(
      name: TestRequester::NAME, jwks_url: nil, delivery_url: nil, procedure_codes: ['00'], preview_exemptions: [],
      key_set: TestRequester.key_set,
    )
  end

  it 'knows no test requester in production' do
    with_environment('COMMON_SERVICES_ENVIRONMENT' => 'prod') do
      expect { directory.find(TestRequester::ID) }.to raise_error(EvidenceRequesterNotFound)
    end
  end
end
