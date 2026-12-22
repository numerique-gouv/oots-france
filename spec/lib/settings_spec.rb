require 'rails_helper'

RSpec.describe Settings do
  # `SettingsEnvironment` builds it, the initializer of the worker being verified
  # against the same one; the short name is what the examples below read.
  def filled = complete_environment

  describe '.verify!' do
    it 'passes when every required variable is filled in' do
      with_environment(filled) do
        expect { described_class.verify! }.not_to raise_error
      end
    end

    it 'names every missing variable at once, rather than the first one' do
      with_environment(filled.merge('OOTS_FRANCE_URL' => nil, 'DOMIBUS_PASSWORD' => nil)) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /OOTS_FRANCE_URL, DOMIBUS_PASSWORD/)
      end
    end

    # A variable set to spaces is the failure mode a hand-edited `.env` really
    # produces, and it reaches much further than an absent one before failing.
    it 'treats a blank variable as missing' do
      with_environment(filled.merge('DOMIBUS_PASSWORD' => '   ')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /DOMIBUS_PASSWORD/)
      end
    end

    # CA3: what became a constant of the code is no longer read, so a line a
    # `.env.oots` installed before still carries changes nothing.
    it 'ignores a variable that became a constant of the code' do
      stale = { 'DELAI_MAX_ATTENTE_DOMIBUS' => '1', 'PAYS_SERVICES_COMMUNS' => 'DK' }

      with_environment(filled.merge(stale)) do
        expect { described_class.verify! }.not_to raise_error
        expect(DomibusClient.connection.options.to_h).to include(open_timeout: 30, timeout: 30)
        expect(CommonServicesInstance.new('eb').name).to start_with('fr.eb.')
      end
    end

    # CA2: none of the variables that became constants of the code is asked
    # for any more.
    it 'starts on an environment that carries none of the variables that became constants' do
      removed = %w[
        DELAI_EXPIRATION_REQUETEUR_MINUTES DELAI_EXPIRATION_FOURNISSEUR_MINUTES DELAI_REDIRECTION_REQUETEUR_MINUTES
        DELAI_REDIRECTION_FOURNISSEUR_MINUTES DELAI_PREVISUALISATION_REQUETEUR_MINUTES
        DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES AVEC_DELAI_EXPIRATION DUREE_RETENTION_JOURNAL_MOIS
        TYPE_IDENTIFIANT_EXPEDITEUR_DOMIBUS SIRET_DESTINATAIRE_API_PARTICULIER IDENTIFIANT_REQUETEUR_DEMARCHE
        IDENTIFIANT_REQUETEUR_DEMONSTRATION_PUBLIQUE LOGIN_API_REST LOGIN_NOTIFICATION_DOMIBUS
        CERTIFICATS_SERVICES_COMMUNS UTILISATEUR_BASE_DE_DONNEES NOM_BASE_DE_DONNEES
      ]

      with_environment(filled.merge(removed.index_with { nil })) do
        expect { described_class.verify! }.not_to raise_error
      end
    end

    # CA3: a timeout, its switch and the retention left over in a `.env.oots`
    # are read by nothing — neither the start, nor the sweep
    # of the exchanges, nor the purge of the log.
    it 'applies the constants whatever a stale timeout, switch or retention says' do
      stale = { 'DELAI_EXPIRATION_REQUETEUR_MINUTES' => '1', 'AVEC_DELAI_EXPIRATION' => 'false',
                'DUREE_RETENTION_JOURNAL_MOIS' => '1' }
      waiting = create(:exchange, :sent, created_at: 5.minutes.ago)
      overdue = create(:exchange, :sent, created_at: 7.minutes.ago)
      kept = create(:audit_event, occurred_at: 11.months.ago)
      erased = create(:audit_event, occurred_at: 13.months.ago)

      with_environment(filled.merge(stale)) do
        expect { described_class.verify! }.not_to raise_error

        ExpireExchangesJob.perform_now
        PurgeAuditEventsJob.perform_now
      end

      expect([waiting.reload.status, overdue.reload.status]).to eq(%w[sent failed])
      expect(AuditEvent.where(id: [kept.id, erased.id]).pluck(:id)).to eq([kept.id])
    end
  end

  # The scheme France announces itself under is judged by the rules on an
  # agent's identifier, `R-EDM-ERR-C004` and `R-EDM-RESP-C039` among them.
  describe 'the scheme of the French provider' do
    %w[urn:cef.eu:names:identifier:EAS:0009 urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR].each do |scheme|
      it "starts under #{scheme}" do
        with_environment(filled.merge('FRENCH_PROVIDER_ID_SCHEME' => scheme)) do
          expect { described_class.verify! }.not_to raise_error
        end
      end
    end

    it 'refuses to start under a scheme the rules do not admit for an agent' do
      with_environment(filled.merge('FRENCH_PROVIDER_ID_SCHEME' => 'SIRET')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /FRENCH_PROVIDER_ID_SCHEME/)
      end
    end
  end

  # The real FranceConnect+ is declared by its three variables, the fake by its
  # address alone, and the demonstration needs one declared to offer anything at all. Neither is in REQUIRED: a
  # deployment declares the fake, the real one, or both.
  describe 'the FranceConnect+ a deployment declares' do
    def only_the_real
      filled.merge(no_france_connect).merge(Settings::FRANCE_CONNECT.fetch('real').each_value.index_with { 'valeur' })
    end

    # CA3: a card served in silence on a configuration that declares nothing
    # would lead to a refusal known in advance, and none at all would leave the
    # demonstration with no way in and nothing said about it.
    it 'refuses a configuration that declares none, naming the address of the fake and the three variables of the real one' do
      with_environment(filled.merge(no_france_connect)) do
        expect { described_class.verify! }.to raise_error(ConfigurationError) do |error|
          expect(error.message).to include('Aucun FranceConnect+ déclaré',
            *Settings::FRANCE_CONNECT.each_value.flat_map(&:values))
        end
      end
    end

    # CA13: an issuer without its credentials is a declaration begun and left
    # with holes, which the start refuses rather than serving half of.
    it 'refuses a declaration with holes, naming every variable it lacks at once' do
      with_environment(only_the_real.merge('REAL_FRANCE_CONNECT_CLIENT_SECRET' => '',
        'REAL_FRANCE_CONNECT_CLIENT_ID' => '')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError) do |error|
          expect(error.message).to include('REAL_FRANCE_CONNECT_CLIENT_SECRET',
            'REAL_FRANCE_CONNECT_CLIENT_ID')
        end
      end
    end

    # CA6: the fake is declared by its address alone, and its credentials are
    # the constants of the code whatever the environment says.
    it 'declares the fake by its address alone, with the credentials of the code' do
      only_the_fake = filled.merge(no_france_connect)
        .merge('FAKE_FRANCE_CONNECT_ISSUER' => 'http://localhost:3100/api/v2')

      with_environment(only_the_fake) do
        expect { described_class.verify! }.not_to raise_error
        expect(described_class.france_connect_instance('fake')).to have_attributes(
          issuer: 'http://localhost:3100/api/v2', client_id: FranceConnectInstance::FAKE_CLIENT_ID,
          client_secret: FranceConnectInstance::FAKE_CLIENT_SECRET
        )
      end
    end

    describe 'the fake on a deployment of production' do
      let(:fake) { Settings::FRANCE_CONNECT.fetch('fake').values }

      def refusal_in(environment)
        message = nil
        with_environment(environment) do
          expect { described_class.verify! }.to raise_error(ConfigurationError) { |error| message = error.message }
        end
        message
      end

      # CA1
      it 'refuses it where the deployment joins the directories of production' do
        message = refusal_in(filled.merge('COMMON_SERVICES_ENVIRONMENT' => 'prod'))

        expect(message).to include('Le faux FranceConnect+ est déclaré', *fake, 'COMMON_SERVICES_ENVIRONMENT')
        expect(message).not_to include('API_PARTICULIER_URL')
      end

      it 'reads the directories of production whatever their case, as a DNS name is read' do
        expect(refusal_in(filled.merge('COMMON_SERVICES_ENVIRONMENT' => ' PROD '))).to include('COMMON_SERVICES_ENVIRONMENT')
      end

      it 'refuses it beside the real one as well' do
        message = refusal_in(only_the_real.merge(fake.index_with { 'valeur' }, 'COMMON_SERVICES_ENVIRONMENT' => 'prod'))

        expect(message).to include('Le faux FranceConnect+ est déclaré')
      end

      # CA2
      it 'refuses it where the deployment joins an API Particulier other than its staging' do
        message = refusal_in(filled.merge('API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr'))

        expect(message).to include(*fake, 'API_PARTICULIER_URL')
        expect(message).not_to include('COMMON_SERVICES_ENVIRONMENT')
      end

      # CA13: the address alone is what declares the fake, so it alone is named,
      # in every language the message is read in.
      it 'asks for the address of the fake alone to be emptied' do
        environment = filled.merge('COMMON_SERVICES_ENVIRONMENT' => 'prod')

        french = refusal_in(environment)
        english = I18n.with_locale(:en) { refusal_in(environment) }

        expect([french, english]).to match([include('Vider FAKE_FRANCE_CONNECT_ISSUER et'),
                                            include('Empty FAKE_FRANCE_CONNECT_ISSUER and')])
        expect([french, english]).to all(satisfy { |message| !message.match?(/trois|three/) })
      end

      # CA3: both markers in the one refusal.
      it 'names every marker of production at once' do
        message = refusal_in(filled.merge('COMMON_SERVICES_ENVIRONMENT' => 'prod',
          'API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr'))

        expect(message).to include(*fake, 'COMMON_SERVICES_ENVIRONMENT', 'API_PARTICULIER_URL')
      end

      it 'takes for production an address that only begins like the staging' do
        message = refusal_in(filled.merge('API_PARTICULIER_URL' => "#{Settings::API_PARTICULIER_STAGING}.example.org"))

        expect(message).to include('API_PARTICULIER_URL')
      end

      # CA6 and CA9: acceptance, a development machine and a runner.
      ['', '/'].each do |suffix|
        it "lets the fake be declared on the directories of acceptance and the staging written #{suffix.empty? ? 'bare' : 'with a final slash'}" do
          with_environment(filled.merge('COMMON_SERVICES_ENVIRONMENT' => 'acc',
            'API_PARTICULIER_URL' => "#{Settings::API_PARTICULIER_STAGING}#{suffix}")) do
            expect { described_class.verify! }.not_to raise_error
          end
        end
      end

      # CA7
      it 'starts a deployment of production that declares the real one alone' do
        with_environment(only_the_real.merge('COMMON_SERVICES_ENVIRONMENT' => 'prod',
          'API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr')) do
          expect { described_class.verify! }.not_to raise_error
        end
      end

      # The scripts read the staging in the template, the contract in the
      # constant: the two must name the same address.
      it 'holds the staging the template gives API_PARTICULIER_URL' do
        line = Rails.root.join('.env.oots.template').readlines.find { |l| l.start_with?('API_PARTICULIER_URL=') }

        expect(line.split('=', 2).last.split.first).to eq(Settings::API_PARTICULIER_STAGING)
      end
    end

    it 'is content with one of the two declared in full' do
      with_environment(only_the_real) do
        expect { described_class.verify! }.not_to raise_error
      end
    end

    it 'reads the declared ones in the order the home page offers them' do
      with_environment(filled.merge(Settings::FRANCE_CONNECT.fetch('real').each_value.index_with { 'valeur' })) do
        expect(described_class.france_connect_instances.map(&:name)).to eq(%w[real fake])
      end
    end

    it 'reads one by its name, and answers nothing for a name it does not declare' do
      with_environment(only_the_real) do
        expect(described_class.france_connect_instance('real'))
          .to have_attributes(issuer: 'valeur', client_id: 'valeur', client_secret: 'valeur')
        expect(described_class.france_connect_instance('fake')).to be_nil
        expect(described_class.france_connect_instance('un-nom-invente')).to be_nil
      end
    end

    # The issuer is the base every endpoint is rebuilt on, so a trailing slash
    # would double the one the published path carries.
    it 'reads an issuer without its trailing slash' do
      with_environment(only_the_real.merge('REAL_FRANCE_CONNECT_ISSUER' => 'https://auth.test/api/v2/')) do
        expect(described_class.france_connect_instance('real').issuer).to eq('https://auth.test/api/v2')
      end
    end
  end

  describe '.production?' do
    def production_in(environment) = with_environment(environment) { described_class.production? }

    it 'is not on the directories of acceptance and the staging of API Particulier' do
      expect(production_in(outside_production)).to be(false)
    end

    it 'is on the directories of production, whatever their case' do
      expect(production_in(outside_production.merge('COMMON_SERVICES_ENVIRONMENT' => ' PROD '))).to be(true)
    end

    it 'is on an API Particulier other than its staging' do
      expect(production_in(outside_production.merge('API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr')))
        .to be(true)
    end
  end

  # The ProConnect of the administration space: three variables, all or none,
  # and a list of admitted domains that is never empty (CA12).
  describe 'the ProConnect of the administration space' do
    def declared = filled.merge(Settings::PROCONNECT.each_value.index_with { 'valeur' })

    it 'starts on a deployment that declares none, and reads none' do
      with_environment(filled.merge(no_proconnect)) do
        expect { described_class.verify! }.not_to raise_error
        expect(described_class.proconnect_instance).to be_nil
      end
    end

    it 'refuses an issuer declared alone, naming the two credentials it lacks' do
      with_environment(filled.merge(no_proconnect).merge('PROCONNECT_ISSUER' => 'https://auth.test/api/v2')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError) do |error|
          expect(error.message).to include('PROCONNECT_CLIENT_ID', 'PROCONNECT_CLIENT_SECRET')
          expect(error.message).not_to include('PROCONNECT_ISSUER')
        end
      end
    end

    it 'reads a declaration in full, the issuer without its trailing slash' do
      with_environment(declared.merge('PROCONNECT_ISSUER' => 'https://auth.test/api/v2/')) do
        expect { described_class.verify! }.not_to raise_error
        expect(described_class.proconnect_instance)
          .to have_attributes(issuer: 'https://auth.test/api/v2', client_id: 'valeur', client_secret: 'valeur')
      end
    end

    context 'with development credentials' do
      let(:proconnect) { { issuer: 'https://fca.test/api/v2', client_id: 'client' } }
      let(:credentials) { { proconnect: } }

      before do
        allow(Rails.application).to receive(:credentials).and_return(credentials)
      end

      def in_development
        allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new('development'))
      end

      it 'fills in development what the environment leaves empty' do
        in_development
        proconnect[:client_secret] = 'secret'

        with_environment(filled.merge(no_proconnect)) do
          expect(described_class.proconnect_instance)
            .to have_attributes(issuer: 'https://fca.test/api/v2', client_id: 'client', client_secret: 'secret')
        end
      end

      it 'lets the environment win over them' do
        in_development
        proconnect[:client_secret] = 'secret'

        with_environment(filled.merge(no_proconnect).merge('PROCONNECT_ISSUER' => 'https://autre.test/api/v2')) do
          expect(described_class.proconnect_instance.issuer).to eq('https://autre.test/api/v2')
        end
      end

      it 'refuses a declaration the credentials leave with holes, naming what is missing' do
        in_development

        with_environment(filled.merge(no_proconnect)) do
          expect { described_class.verify! }.to raise_error(ConfigurationError) do |error|
            expect(error.message).to include('PROCONNECT_CLIENT_SECRET')
            expect(error.message).not_to include('PROCONNECT_ISSUER')
          end
        end
      end

      it 'reads none of them outside development' do
        proconnect[:client_secret] = 'secret'

        with_environment(filled.merge(no_proconnect)) do
          expect(described_class.proconnect_instance).to be_nil
          expect { described_class.verify! }.not_to raise_error
        end
      end
    end

    it 'refuses an empty list of admitted domains, naming the variable' do
      with_environment(filled.merge(Settings::AGENT_DOMAINS => ' , ')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /PROCONNECT_AGENT_DOMAINS/)
      end
    end

    it 'reads the admitted domains cut at the commas, trimmed and in lower case' do
      with_environment(Settings::AGENT_DOMAINS => ' Numerique.gouv.fr, sous.numerique.gouv.fr ,,') do
        expect(described_class.proconnect_agent_domains).to eq(%w[numerique.gouv.fr sous.numerique.gouv.fr])
      end
    end
  end

  describe '.audit_trail_encryption' do
    # Read while the framework boots, so it cannot raise: `rails db:test:prepare`
    # and the task that renders the specimen messages both load the application
    # without ever reading the log, and neither carries the keys. `REQUIRED`
    # stays the guard — the three are listed there, so `config.ru` refuses to
    # serve without them.
    it 'reads the keys without raising when they are absent' do
      absent = %w[AUDIT_TRAIL_PRIMARY_KEY AUDIT_TRAIL_DETERMINISTIC_KEY AUDIT_TRAIL_KEY_DERIVATION_SALT]
        .index_with { nil }

      with_environment(absent) do
        expect(described_class.audit_trail_encryption.values).to all(be_nil)
      end
    end

    it 'is guarded by REQUIRED rather than at the point of use' do
      expect(Settings::REQUIRED).to include(
        'AUDIT_TRAIL_PRIMARY_KEY', 'AUDIT_TRAIL_DETERMINISTIC_KEY', 'AUDIT_TRAIL_KEY_DERIVATION_SALT',
      )
    end
  end

  # The reserve of homologation, as a switch: no chapter names it, and nothing
  # said keeps the door shut.
  describe 'whether requesting is open at all' do
    it 'is open when the switch says so' do
      with_environment(Settings::EVIDENCE_REQUEST_SWITCH => 'true') do
        expect(described_class).to be_evidence_request_enabled
      end
    end

    it 'is locked when the switch is not set' do
      with_environment(Settings::EVIDENCE_REQUEST_SWITCH => nil) do
        expect(described_class).not_to be_evidence_request_enabled
      end
    end

    # The shape a deployment actually produces: `.env.oots.template` writes the
    # name with nothing after the `=`, where a spec is tempted to test the
    # absent key instead.
    it 'is locked when the switch is posed and left empty' do
      with_environment(Settings::EVIDENCE_REQUEST_SWITCH => '') do
        expect(described_class).not_to be_evidence_request_enabled
      end
    end

    it 'is locked by an explicit false' do
      with_environment(Settings::EVIDENCE_REQUEST_SWITCH => 'false') do
        expect(described_class).not_to be_evidence_request_enabled
      end
    end

    # Refused where it is written rather than read as a silent no: the caller
    # would receive a `501` saying nothing of the value that produced it, and
    # the deployment would believe requesting open.
    it 'refuses a switch that is neither true nor false, naming it' do
      with_environment(filled.merge(Settings::EVIDENCE_REQUEST_SWITCH => 'vrai')) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /EVIDENCE_REQUEST_ENABLED vaut « vrai »/)
      end
    end

    # The value is compared unstripped, and the padding is what makes the
    # difference: « ` true` » reads as anything but `true`, so tolerating it
    # here would keep locked what the deployment meant to open.
    it 'refuses a switch padded with a space, which reads as the wrong answer' do
      with_environment(filled.merge(Settings::EVIDENCE_REQUEST_SWITCH => ' true')) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /EVIDENCE_REQUEST_ENABLED/)
      end
    end

    # The refusal belongs to the reader and not to the contract alone, which
    # `config.ru` runs in the web process only.
    it 'refuses it at the point of use too, without any contract having run' do
      with_environment(Settings::EVIDENCE_REQUEST_SWITCH => 'vrai') do
        expect { described_class.evidence_request_enabled? }
          .to raise_error(ConfigurationError, /EVIDENCE_REQUEST_ENABLED vaut « vrai »/)
      end
    end

    # What says the rule is the first of `verify!`, rather than leaving it to
    # the position of a line: with the rest of REQUIRED absent, the refusal
    # that comes out still names the switch and not the missing variables.
    it 'names the switch before anything else is judged' do
      alone = Settings::REQUIRED.index_with { nil }.merge(Settings::EVIDENCE_REQUEST_SWITCH => 'vrai')

      with_environment(alone) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /EVIDENCE_REQUEST_ENABLED vaut « vrai »/)
      end
    end

    %w[true false].each do |value|
      it "starts with the switch set to #{value}" do
        with_environment(filled.merge(Settings::EVIDENCE_REQUEST_SWITCH => value)) do
          expect { described_class.verify! }.not_to raise_error
        end
      end
    end
  end

  describe '.private_key_jwk' do
    it 'decodes the base64-wrapped JWK' do
      jwk = { 'kty' => 'RSA', 'n' => 'abc', 'e' => 'AQAB' }

      with_environment('PRIVATE_KEY_JWK_BASE64' => Base64.strict_encode64(jwk.to_json)) do
        expect(described_class.private_key_jwk).to eq(jwk)
      end
    end

    # Read through the accessor and nowhere else: an unset key discovered at
    # the point of use surfaces mid-request, as a deserialisation error nobody
    # can trace back to a missing variable.
    it 'raises a configuration error when unset' do
      with_environment('PRIVATE_KEY_JWK_BASE64' => nil) do
        expect { described_class.private_key_jwk }
          .to raise_error(ConfigurationError, /PRIVATE_KEY_JWK_BASE64/)
      end
    end
  end

  describe '.delivery_signing_key_jwk' do
    it 'decodes the base64-wrapped JWK, distinctly from the key of the beneficiary token' do
      with_environment(
        'DELIVERY_SIGNING_KEY_JWK_BASE64' => Base64.strict_encode64({ 'kid' => 'remise' }.to_json),
        'PRIVATE_KEY_JWK_BASE64' => Base64.strict_encode64({ 'kid' => 'jeton' }.to_json),
      ) do
        expect(described_class.delivery_signing_key_jwk).to eq('kid' => 'remise')
        expect(described_class.private_key_jwk).to eq('kid' => 'jeton')
      end
    end

    # CA5 of OOTS-346: refused at startup, by name, like every key.
    it 'is guarded by REQUIRED rather than at the point of use' do
      with_environment(filled.merge('DELIVERY_SIGNING_KEY_JWK_BASE64' => nil)) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /DELIVERY_SIGNING_KEY_JWK_BASE64/)
      end
    end
  end

  describe 'the key of the demonstration procedure' do
    it 'decodes the base64-wrapped JWK, distinctly from the key of the beneficiary token' do
      with_environment(
        'FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64' => Base64.strict_encode64({ 'kid' => 'démarche' }.to_json),
        'PRIVATE_KEY_JWK_BASE64' => Base64.strict_encode64({ 'kid' => 'jeton' }.to_json),
      ) do
        expect(described_class.france_connect_private_key_jwk).to eq('kid' => 'démarche')
        expect(described_class.private_key_jwk).to eq('kid' => 'jeton')
      end
    end

    it 'raises a configuration error when unset' do
      with_environment('FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64' => nil) do
        expect { described_class.france_connect_private_key_jwk }
          .to raise_error(ConfigurationError, /FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64/)
      end
    end

    # FranceConnect+ pairs `A256GCM` with these two and no other. Any other
    # value is refused where it can still be corrected: the exchange that would
    # otherwise fail happens inside FranceConnect+, with a user midway through
    # an authentication.
    it 'starts on either algorithm FranceConnect+ accepts' do
      Settings::FRANCE_CONNECT_KEY_ALGORITHMS.each do |algorithm|
        with_environment(filled.merge('FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64' => france_connect_key(algorithm))) do
          expect { described_class.verify! }.not_to raise_error
        end
      end
    end

    it 'refuses to start on an algorithm FranceConnect+ does not accept' do
      with_environment(filled.merge('FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64' => france_connect_key('RSA1_5'))) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /RSA1_5/)
      end
    end

    # The beneficiary token the demonstration procedure emits is signed in ES256
    # and in nothing else, and ES256 is defined on P-256 alone: a key of another
    # type is refused where it can still be corrected, rather than at the first
    # signature with a user midway through a request.
    it 'starts on the curve the beneficiary token is signed on' do
      with_environment(filled) do
        expect { described_class.verify! }.not_to raise_error
      end
    end

    it 'refuses to start on a key that is not on that curve' do
      with_environment(filled.merge('DEMO_SIGNING_KEY_JWK_BASE64' => demo_signing_key(crv: 'P-384'))) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /P-384/)
      end
    end

    # Une clé JWK ne porte `crv` que si on l'y écrit : absent, le refus doit
    # nommer un membre à ajouter plutôt qu'une valeur à récrire, et les deux se
    # corrigent différemment.
    it 'refuses to start on a signing key that declares no curve at all' do
      with_environment(filled.merge('DEMO_SIGNING_KEY_JWK_BASE64' => demo_signing_key(crv: nil))) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /sans valeur/)
      end
    end

    # The delivery of the evidence is signed in ES256 too, with a key of its own.
    it 'refuses to start on a delivery signing key that is not on that curve, naming it' do
      with_environment(filled.merge('DELIVERY_SIGNING_KEY_JWK_BASE64' => demo_signing_key(crv: 'P-384'))) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /DELIVERY_SIGNING_KEY_JWK_BASE64 .*P-384/)
      end
    end

    # A public key passes the curve and signs nothing: refused here rather than
    # at the first delivery.
    it 'refuses to start on a signing key that carries no private scalar' do
      with_environment(filled.merge('DELIVERY_SIGNING_KEY_JWK_BASE64' => demo_signing_key(private: false))) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /DELIVERY_SIGNING_KEY_JWK_BASE64 .*clé privée EC/)
      end
    end

    it 'refuses to start on a signing key whose point is not on the curve' do
      off_curve = JSON.parse(Base64.decode64(demo_signing_key)).merge('y' => Base64.urlsafe_encode64("\x02" * 32, padding: false))

      with_environment(filled.merge('DELIVERY_SIGNING_KEY_JWK_BASE64' => Base64.strict_encode64(off_curve.to_json))) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /DELIVERY_SIGNING_KEY_JWK_BASE64 .*clé privée EC/)
      end
    end

    it 'names both signing keys at once when both are off the curve' do
      off = demo_signing_key(crv: 'P-384')

      with_environment(filled.merge('DELIVERY_SIGNING_KEY_JWK_BASE64' => off,
        'DEMO_SIGNING_KEY_JWK_BASE64' => off)) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /DELIVERY_SIGNING_KEY_JWK_BASE64.*DEMO_SIGNING_KEY_JWK_BASE64/)
      end
    end

    it 'refuses to start on a signing key that is not a key at all' do
      with_environment(filled.merge('DEMO_SIGNING_KEY_JWK_BASE64' => 'pas du base64 de JSON')) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /DEMO_SIGNING_KEY_JWK_BASE64/)
      end
    end

    # A JWK carries no `alg` of its own accord: absent, FranceConnect+ has
    # nothing to pick, and the refusal names a member to add rather than a value
    # to rewrite — the two mistakes are corrected differently.
    it 'refuses to start on a key that declares no algorithm at all' do
      key = Base64.strict_encode64({ kty: 'RSA', use: 'enc' }.to_json)

      with_environment(filled.merge('FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64' => key)) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /ne déclare aucun algorithme/)
      end
    end

    # Filled but meaningless passes the presence check, and would only fail when
    # FranceConnect+ comes to read the key set.
    it 'refuses to start on a value that decodes to no key at all' do
      with_environment(filled.merge('FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64' => 'pas une clé')) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64/)
      end
    end

    # The other way to decode to no key: valid JSON that is not an object. It
    # never reaches the `JSON::ParserError` the rescue catches, and is refused
    # by the guard on the parsed value instead.
    it 'refuses to start on a value that decodes to JSON but not to an object' do
      with_environment(filled.merge('FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64' => Base64.strict_encode64('[1,2,3]'))) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64/)
      end
    end

    # The rule above runs after `reject_unless_present`, so an absent variable
    # must come back named by that one rather than as an unreadable key.
    it 'names the variable when it is absent altogether' do
      with_environment(filled.merge('FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64' => nil)) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /obligatoires absentes ou vides.*FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64/)
      end
    end
  end

  describe '.french_provider_identity' do
    it 'reads the identifier, its scheme and the name together' do
      with_environment('FRENCH_PROVIDER_ID' => '00000000-0000-0000-0000-000000000000',
        'FRENCH_PROVIDER_ID_SCHEME' => 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR',
        'FRENCH_PROVIDER_NAME' => 'FR - Test Evidence Provider') do
        expect(described_class.french_provider_identity)
          .to eq(id: '00000000-0000-0000-0000-000000000000',
            type_id: 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR', name: 'FR - Test Evidence Provider')
      end
    end
  end

  describe '.lcm_authority' do
    it 'reads the authority under one of the two schemes chapter 3.6.3 §3.6 admits' do
      with_environment('LCM_AUTHORITY_ID' => '13002526500013', 'LCM_AUTHORITY_ID_SCHEME' => 'urn:cef.eu:names:identifier:EAS:0009') do
        expect(described_class.lcm_authority).to eq(id: '13002526500013', type_id: 'urn:cef.eu:names:identifier:EAS:0009')
      end
    end

    it 'refuses any other scheme, naming the variable' do
      with_environment('LCM_AUTHORITY_ID' => 'FR', 'LCM_AUTHORITY_ID_SCHEME' => 'urn:example:autorite') do
        expect { described_class.lcm_authority }.to raise_error(ConfigurationError, /LCM_AUTHORITY_ID_SCHEME.*3\.6\.3/)
      end
    end
  end

  describe '.domibus_base_url' do
    # Memoising this at load time would freeze it for the life of the
    # process, and no change of environment could be picked up without a
    # restart.
    it 'is read at each call, never memoised' do
      with_environment('DOMIBUS_BASE_URL' => 'http://premier:8080/domibus') do
        expect(described_class.domibus_base_url).to eq('http://premier:8080/domibus')
      end

      with_environment('DOMIBUS_BASE_URL' => 'http://second:8080/domibus') do
        expect(described_class.domibus_base_url).to eq('http://second:8080/domibus')
      end
    end
  end

  describe '.application_database_role' do
    def unset = Settings::APPLICATION_DATABASE_ROLE.values.index_with(nil)

    it 'is nothing when neither variable is set, the dispositif being optional' do
      with_environment(unset) do
        expect(described_class.application_database_role).to be_nil
      end
    end

    it 'reads the name and the password together' do
      with_environment(unset.transform_values { 'oots_france_app' }) do
        expect(described_class.application_database_role)
          .to eq(username: 'oots_france_app', password: 'oots_france_app')
      end
    end

    # One of the two alone is a typo or a secret lost in a rotation, never a
    # choice. Read as « no role », it would leave `web` and `worker` connecting
    # as the owner and take the engine-level guarantee on the exchange log away
    # without a word — which is the failure the whole measure exists to prevent.
    Settings::APPLICATION_DATABASE_ROLE.each_value do |alone|
      it "refuses #{alone} filled in on its own" do
        with_environment(unset.merge(alone => 'seule')) do
          expect { described_class.application_database_role }.to raise_error(ConfigurationError, /APPLICATION_DATABASE_/)
        end
      end
    end
  end

  describe '.permitted_host?' do
    around do |example|
      with_environment('OOTS_FRANCE_URL' => 'https://oots.example') { example.run }
    end

    it 'admits the host of OOTS_FRANCE_URL, with or without a port, whatever its case' do
      expect(described_class.permitted_host?('oots.example')).to be(true)
      expect(described_class.permitted_host?('oots.example:443')).to be(true)
      expect(described_class.permitted_host?('OOTS.example')).to be(true)
    end

    it 'admits the docker service name the gateway notifies under' do
      expect(described_class.permitted_host?('web:3000')).to be(true)
    end

    it 'refuses any other host' do
      expect(described_class.permitted_host?('autre.example')).to be(false)
      expect(described_class.permitted_host?('oots.example.autre.example')).to be(false)
    end
  end

  describe '.common_services_base_url' do
    it 'reads the variable belonging to the service asked for' do
      with_environment('EVIDENCE_BROKER_BASE_URL' => 'http://web:4001/eb',
        'DATA_SERVICE_DIRECTORY_BASE_URL' => 'http://web:4001/dsd') do
        expect(described_class.common_services_base_url('dsd')).to eq('http://web:4001/dsd')
      end
    end

    # Nil and not a configuration error: the NAPTR record is what names the
    # instance when nothing else does.
    it 'is nil when the variable is unset' do
      with_environment('EVIDENCE_BROKER_BASE_URL' => nil) do
        expect(described_class.common_services_base_url('eb')).to be_nil
      end
    end

    it 'is nil when the variable is blank' do
      with_environment('EVIDENCE_BROKER_BASE_URL' => '   ') do
        expect(described_class.common_services_base_url('eb')).to be_nil
      end
    end
  end
end
