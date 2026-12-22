require 'rails_helper'

RSpec.describe Demo::Registrations do
  def addresses = PublicAddress.demo_registration(described_class.address)

  def registered(entrance) = RequesterRegistration.includes(:procedures).find_by(siret: entrance.requester_id)

  # OOTS-395 CA7: both SIRETs, each with its origin and every admitted procedure.
  it 'registers the two entrances of the demonstration procedure, under every procedure a request admits' do
    described_class.register!(**addresses)

    [Demo::Entrance::CONSOLE, Demo::Entrance::PUBLIC].each do |entrance|
      expect(registered(entrance).procedures.map(&:procedure_code)).to match_array(ProcedureCode::ADMITTED)
    end
  end

  # OOTS-408 RG26, CA18: its own SIRET, its name, `AM1` alone.
  it 'registers the example procedure under its own SIRET, its name and `AM1` alone' do
    described_class.register!(**addresses)

    registration = registered(Demo::Entrance::EXAMPLE)
    expect(registration).to have_attributes(siret: '00000000000008', name: 'DREETS de démonstration (OOTS-France)')
    expect(registration.procedures.map(&:procedure_code)).to eq(['AM1'])
  end

  # OOTS-409 RG14, CA13: the simulated Belgian portal likewise, under its own.
  it 'registers the simulated Belgian portal under its own SIRET, its name and `AM1` alone' do
    described_class.register!(**addresses)

    registration = registered(Demo::Entrance::BELGIAN_EXAMPLE)
    expect(registration).to have_attributes(siret: '00000000000010',
      name: 'Administration belge de démonstration (OOTS-France)')
    expect(registration.procedures.map(&:procedure_code)).to eq(['AM1'])
  end

  it 'exempts none of them from the preview and names no agent' do
    described_class.register!(**addresses)

    registrations = Demo::Entrance::ALL.map { registered(it) }
    expect(registrations.map(&:name)).to contain_exactly('Université de démonstration',
      "Démonstration publique d'OOTS-France", 'DREETS de démonstration (OOTS-France)',
      'Administration belge de démonstration (OOTS-France)')
    registrations.each do |registration|
      expect(registration.procedures.map(&:preview_exemption_basis)).to all(be_nil)
      expect(registration.agent_emails).to be_empty
    end
  end

  it 'registers nothing twice when played again, and puts back what was changed' do
    described_class.register!(**addresses)
    RequesterRegistration.find_by(siret: '00000000000003').update!(origins: ['https://ailleurs.example'])

    expect { described_class.register!(**addresses) }.not_to change(RequesterRegistration, :count)
    expect(RequesterRegistration.find_by(siret: '00000000000003').origins).not_to include('https://ailleurs.example')
  end

  # OOTS-395 CA10, CA22: on a deployment served in HTTPS, its own host, and
  # registrations that pass every check.
  context 'when the deployment is served in HTTPS' do
    before do
      allow(Settings).to receive(:oots_france_url).and_return('https://oots.exemple.fr')
      allow(PublicHost).to receive(:addresses).with('oots.exemple.fr').and_return(['93.184.215.14'])
    end

    it 'declares its origin and addresses under it, valid' do
      registrations = described_class.register!(**addresses)

      expect(registrations).to all(be_valid)
      expect(registrations).to all(have_attributes(origins: ['https://oots.exemple.fr'],
        jwks_url: 'https://oots.exemple.fr/demo/auth/public_keys',
        delivery_url: 'https://oots.exemple.fr/demo/oots/document'))
    end
  end

  # OOTS-395 RG11, RG22: the page's origin, and the service of the stack the
  # worker delivers to.
  context 'when the deployment runs without TLS' do
    before { allow(Settings).to receive(:oots_france_url).and_return('http://localhost:3007') }

    it 'declares the origin of the page and addresses under the service of the stack' do
      registration = described_class.register(Demo::Entrance::PUBLIC, **addresses)

      expect(registration).to have_attributes(origins: ['http://localhost:3007'],
        jwks_url: 'http://web:3007/demo/auth/public_keys', delivery_url: 'http://web:3007/demo/oots/document')
    end
  end
end
