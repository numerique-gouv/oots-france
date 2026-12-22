require 'rails_helper'

RSpec.describe RequesterRegistration do
  let(:registration) do
    { siret: '12345678901234', name: 'Mairie de test', jwks_url: 'https://mairie.example/cles',
      delivery_url: 'https://mairie.example/reception', origins: ['https://demarche.mairie.example'] }
  end

  # The name the examples register under, held public: the address is resolved
  # wherever this deployment runs over TLS.
  before { allow(PublicHost).to receive(:addresses).with('mairie.example').and_return(['93.184.215.14']) }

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

    # OOTS-500 CA9, in production as outside it.
    [{}, { 'COMMON_SERVICES_ENVIRONMENT' => 'prod' }].each do |environment|
      it "refuses the identifier of the test requester#{' in production' if environment.any?}" do
        with_environment(environment) do
          expect { described_class.register!(**registration, siret: TestRequester::ID) }
            .to raise_error(ActiveRecord::RecordInvalid, /réservé au fournisseur de service de test/)
        end
      end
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

  # OOTS-401: the server calls both addresses, so their host must be public.
  describe 'the host of the two addresses' do
    before { allow(Settings).to receive(:oots_france_url).and_return('https://oots.example.fr') }

    def errors_of(**changed)
      described_class.new(**registration, **changed).tap(&:validate).errors
    end

    # CA3.
    it 'refuses a name that resolves to an internal address' do
      allow(PublicHost).to receive(:addresses).with('interne.example').and_return(['10.0.0.5'])

      expect(errors_of(delivery_url: 'https://interne.example/reception')).to be_of_kind(:delivery_url, :internal_host)
    end

    # CA4, RG6.
    it 'refuses a name one of whose addresses is internal' do
      allow(PublicHost).to receive(:addresses).with('mixte.example').and_return(['93.184.215.14', '192.168.1.10'])

      expect(errors_of(jwks_url: 'https://mixte.example/cles')).to be_of_kind(:jwks_url, :internal_host)
    end

    # CA6: in console, the error the team reads. The literal, resolved as the
    # connection would.
    it 'refuses an internal address written as the host, saying why' do
      allow(PublicHost).to receive(:addresses).with('::1').and_call_original

      expect { described_class.register!(**registration, jwks_url: 'https://[::1]/cles') }
        .to raise_error(ActiveRecord::RecordInvalid, /L'adresse des clés doit désigner un hôte public/)
      expect(described_class.count).to eq(0)
    end

    # CA7.
    it 'registers a name whose addresses are all public, and has it called on a public host alone' do
      registered = described_class.register!(**registration)

      expect(registered).to be_persisted
      expect(registered.to_evidence_requester.public_hosts_only).to be(true)
    end

    it 'registers a name that does not resolve' do
      allow(PublicHost).to receive(:addresses).with('absent.example').and_raise(SocketError)

      expect(described_class.register!(**registration, delivery_url: 'https://absent.example/reception')).to be_persisted
    end

    # CA16, RG12: the stack's own hosts, where this deployment runs without TLS.
    it 'neither checks nor has checked a host where this deployment runs in http' do
      allow(Settings).to receive(:oots_france_url).and_return('http://web:3000')
      allow(PublicHost).to receive(:addresses)

      registered = described_class.register!(**registration, jwks_url: 'http://web:4000/cles',
        delivery_url: 'http://web:4000/reception')

      expect(registered).to be_persisted
      expect(registered.to_evidence_requester.public_hosts_only).to be(false)
      expect(PublicHost).not_to have_received(:addresses)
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

  describe '.framing_origins' do
    def register(siret, origin, procedure_code)
      described_class.register!(siret:, name: siret, jwks_url: 'https://portail.exemple.fr/cles',
        delivery_url: 'https://portail.exemple.fr/oots/document', origins: [origin], procedures: { procedure_code => nil })
    end

    it 'gathers the origins of every registration carrying the procedure, and of no other' do
      register('00000000000011', 'https://a.exemple.fr', 'T1')
      register('00000000000012', 'https://b.exemple.fr', 'R1')
      register('00000000000013', 'https://c.exemple.fr', 'T1')

      expect(described_class.framing_origins('T1')).to contain_exactly('https://a.exemple.fr', 'https://c.exemple.fr')
      expect(described_class.framing_origins('R1')).to eq(['https://b.exemple.fr'])
      expect(described_class.framing_origins('T2')).to be_empty
    end
  end

  describe '.withdraw' do
    it 'removes the registration and its procedures' do
      described_class.register!(**registration, procedures: { 'T1' => nil })

      described_class.withdraw(registration[:siret])

      expect([described_class.count, RequesterRegistration::Procedure.count]).to eq([0, 0])
    end
  end

  describe '#agent_emails' do
    it 'keeps the addresses the team named, trimmed and in lower case' do
      registered = described_class.register!(**registration, agent_emails: [' C.Durand@Bourses-Exemple.gouv.fr ', ''])

      expect(registered.reload.agent_emails).to eq(['c.durand@bourses-exemple.gouv.fr'])
    end

    it 'names an agent regardless of the case ProConnect returns' do
      registered = described_class.register!(**registration, agent_emails: ['c.durand@bourses-exemple.gouv.fr'])

      expect([registered.names?('C.DURAND@bourses-exemple.gouv.fr'), registered.names?('j.petit@bourses-exemple.gouv.fr'),
              registered.names?(nil)]).to eq([true, false, false])
    end

    it 'names nobody by default' do
      expect(described_class.register!(**registration).names?('c.durand@bourses-exemple.gouv.fr')).to be(false)
    end
  end

  describe '#amend' do
    subject(:registered) { described_class.register!(**registration, procedures: { 'T1' => nil, 'T2' => nil }) }

    let(:amendment) do
      { origins: ['https://demarche.mairie.example', 'https://recette.mairie.example'],
        jwks_url: 'https://mairie.example/nouvelles-cles', delivery_url: 'https://mairie.example/nouvelle-reception',
        exemptions: { 'T2' => 'Décret de test, article 4' } }
    end

    it 'saves what the space changes, and the exemption of each procedure' do
      expect(registered.amend(**amendment)).to be(true)

      expect(described_class.find_by!(siret: registration[:siret]).to_evidence_requester).to have_attributes(
        jwks_url: 'https://mairie.example/nouvelles-cles', delivery_url: 'https://mairie.example/nouvelle-reception',
        procedure_codes: contain_exactly('T1', 'T2'), preview_exemptions: ['T2'],
      )
      expect(registered.reload.origins).to eq(amendment[:origins])
    end

    it 'lifts an exemption the form carries as none, and keeps one it does not carry' do
      registered.amend(**amendment, exemptions: { 'T1' => 'Arrêté de test', 'T2' => 'Décret de test, article 4' })

      registered.amend(**amendment, exemptions: { 'T1' => nil })

      expect(registered.reload.to_evidence_requester.preview_exemptions).to eq(['T2'])
    end

    it 'neither adds nor removes a procedure, and ignores a code it does not carry' do
      registered.amend(**amendment, exemptions: { 'R1' => 'Décret de test' })

      expect(registered.reload.procedures.map(&:procedure_code)).to contain_exactly('T1', 'T2')
    end

    it 'saves nothing when an exemption lacks its basis or an origin carries a path' do
      refused = registered.amend(**amendment, origins: ['https://demarche.mairie.example/candidature'],
        exemptions: { 'T1' => '' })

      expect(refused).to be(false)
      expect(registered.errors.attribute_names).to include(:origins)
      expect(registered.procedures.find { |procedure| procedure.procedure_code == 'T1' }.errors)
        .to include(:preview_exemption_basis)
      expect(described_class.find_by!(siret: registration[:siret])).to have_attributes(
        origins: registration[:origins], jwks_url: registration[:jwks_url],
      )
      expect(described_class.find_by!(siret: registration[:siret]).to_evidence_requester.preview_exemptions).to be_empty
    end
  end
end
