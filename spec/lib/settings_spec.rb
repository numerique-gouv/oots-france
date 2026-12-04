require 'rails_helper'

RSpec.describe Settings do
  # `SettingsEnvironment` builds it, the initializer of the worker being verified
  # against the same one; the short name is what the examples below read.
  def filled = complete_environment

  # 1000 satisfies the numeric check for every other duration; retention is read
  # in months, and twelve is its floor rather than its value.
  def lawful = filled.merge('DUREE_RETENTION_JOURNAL_MOIS' => '12')

  describe '.verify!' do
    it 'passes when every required variable is filled in' do
      with_environment(filled) do
        expect { described_class.verify! }.not_to raise_error
      end
    end

    # Checked at startup like presence: read at the point of use instead, a
    # delay of « bientôt » would only fail on the first request. Both are named
    # here rather than derived from NUMERIC, so dropping one from it shows.
    %w[DELAI_MAX_SERVICES_COMMUNS DUREE_CACHE_SERVICES_COMMUNS DELAI_MAX_ATTENTE_DOMIBUS
       DEBIT_MAX_RESOLUTION_PAR_MINUTE].each do |name|
      it "refuses #{name} when it is not a whole number" do
        with_environment(filled.merge(name => 'bientôt')) do
          expect { described_class.verify! }
            .to raise_error(ConfigurationError, /#{name} \(« bientôt »\)/)
        end
      end
    end

    # A delay of minus one passes `Integer()` and would reach Faraday as it is.
    it 'refuses a duration that is a number but not a positive one' do
      with_environment(filled.merge('DELAI_MAX_SERVICES_COMMUNS' => '-1')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /entiers positifs/)
      end
    end

    # Named at once, like the absent ones: correcting one to discover the next
    # on the following deployment is the cycle this check exists to spare.
    it 'names every malformed number at once, rather than the first' do
      wrong = { 'DELAI_MAX_SERVICES_COMMUNS' => 'bientôt', 'DUREE_CACHE_SERVICES_COMMUNS' => 'longtemps' }

      with_environment(filled.merge(wrong)) do
        expect { described_class.verify! }.to raise_error(ConfigurationError) do |erreur|
          expect(erreur.message).to include('DELAI_MAX_SERVICES_COMMUNS', 'DUREE_CACHE_SERVICES_COMMUNS')
        end
      end
    end

    it 'names every missing variable at once, rather than the first one' do
      with_environment(filled.merge('URL_OOTS_FRANCE' => nil, 'LOGIN_API_REST' => nil)) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /URL_OOTS_FRANCE, LOGIN_API_REST/)
      end
    end

    # A variable set to spaces is the failure mode a hand-edited `.env` really
    # produces, and it reaches much further than an absent one before failing.
    it 'treats a blank variable as missing' do
      with_environment(filled.merge('SUFFIXE_IDENTIFIANTS_DOMIBUS' => '   ')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /SUFFIXE_IDENTIFIANTS_DOMIBUS/)
      end
    end
  end

  # The scheme France announces itself under is judged by the rules on an
  # agent's identifier, `R-EDM-ERR-C004` and `R-EDM-RESP-C039` among them.
  describe 'the scheme of the French provider' do
    %w[urn:cef.eu:names:identifier:EAS:0009 urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR].each do |scheme|
      it "starts under #{scheme}" do
        with_environment(lawful.merge('TYPE_IDENTIFIANT_FOURNISSEUR_FRANCAIS' => scheme)) do
          expect { described_class.verify! }.not_to raise_error
        end
      end
    end

    it 'refuses to start under a scheme the rules do not admit for an agent' do
      with_environment(lawful.merge('TYPE_IDENTIFIANT_FOURNISSEUR_FRANCAIS' => 'SIRET')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /TYPE_IDENTIFIANT_FOURNISSEUR_FRANCAIS/)
      end
    end
  end

  describe 'the retention of the exchange log' do
    # Keeping it less than twelve months breaks article 17(4) as surely as not
    # keeping it, and the nightly purge would carry that out silently.
    it 'refuses a retention shorter than the twelve months the regulation imposes' do
      with_environment(lawful.merge('DUREE_RETENTION_JOURNAL_MOIS' => '6')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /article 17\(4\)/)
      end
    end

    # The one condition a stray `>` in place of `>=` would flip.
    it 'accepts exactly the floor' do
      with_environment(lawful) do
        expect { described_class.verify! }.not_to raise_error
        expect(described_class.audit_trail_retention).to eq(Settings::LAWFUL_RETENTION_MONTHS.months)
      end
    end

    it 'accepts a longer one, the twelve months being a floor' do
      with_environment(lawful.merge('DUREE_RETENTION_JOURNAL_MOIS' => '24')) do
        expect { described_class.verify! }.not_to raise_error
        expect(described_class.audit_trail_retention).to eq(24.months)
      end
    end
  end

  # Chapter 4.4: the interval an Online Procedure Portal waits « shall be
  # configured to a value that exceeds the timeout interval of the Data
  # Service ». Set the other way round, this side gives up while the
  # correspondent may still answer.
  # A FranceConnect+ is declared by its three variables, and the demonstration
  # needs one declared to offer anything at all. Neither is in REQUIRED: a
  # deployment declares the fake, the real one, or both.
  describe 'the FranceConnect+ a deployment declares' do
    def only_the_real
      filled.merge(no_france_connect).merge(Settings::FRANCE_CONNECT.fetch('real').each_value.index_with { 'valeur' })
    end

    # CA3: a card served in silence on a configuration that declares nothing
    # would lead to a refusal known in advance, and none at all would leave the
    # demonstration with no way in and nothing said about it.
    it 'refuses a configuration that declares none, naming the six variables' do
      with_environment(filled.merge(no_france_connect)) do
        expect { described_class.verify! }.to raise_error(ConfigurationError) do |refus|
          expect(refus.message).to include('Aucun FranceConnect+ déclaré',
            *Settings::FRANCE_CONNECT.each_value.flat_map(&:values))
        end
      end
    end

    # CA13: an issuer without its credentials is a declaration begun and left
    # with holes, which the start refuses rather than serving half of.
    it 'refuses a declaration with holes, naming every variable it lacks at once' do
      with_environment(only_the_real.merge('SECRET_CLIENT_VRAI_FRANCE_CONNECT' => '',
        'IDENTIFIANT_CLIENT_VRAI_FRANCE_CONNECT' => '')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError) do |refus|
          expect(refus.message).to include('SECRET_CLIENT_VRAI_FRANCE_CONNECT',
            'IDENTIFIANT_CLIENT_VRAI_FRANCE_CONNECT')
        end
      end
    end

    # CA14: an installation whose `.env.oots` predates the two sets of names
    # carries `URL_FAUX_FRANCE_CONNECT` and neither credential — a declaration
    # with holes, and the refusal names the two to add rather than starting on a
    # deployment that would offer no card.
    it 'refuses a file written before the two sets of names, naming the credentials it lacks' do
      ancien = filled.merge(no_france_connect)
        .merge('URL_FAUX_FRANCE_CONNECT' => 'http://localhost:3100/api/v2')

      with_environment(ancien) do
        expect { described_class.verify! }.to raise_error(ConfigurationError) do |refus|
          expect(refus.message).to include('IDENTIFIANT_CLIENT_FAUX_FRANCE_CONNECT',
            'SECRET_CLIENT_FAUX_FRANCE_CONNECT')
        end
      end
    end

    describe 'the fake on a deployment of production' do
      let(:fake) { Settings::FRANCE_CONNECT.fetch('fake').values }

      def refusal_in(environment)
        message = nil
        with_environment(environment) do
          expect { described_class.verify! }.to raise_error(ConfigurationError) { |refus| message = refus.message }
        end
        message
      end

      # CA1
      it 'refuses it where the deployment joins the directories of production' do
        message = refusal_in(filled.merge('ENVIRONNEMENT_SERVICES_COMMUNS' => 'prod'))

        expect(message).to include('Le faux FranceConnect+ est déclaré', *fake, 'ENVIRONNEMENT_SERVICES_COMMUNS')
        expect(message).not_to include('URL_API_PARTICULIER')
      end

      it 'reads the directories of production whatever their case, as a DNS name is read' do
        expect(refusal_in(filled.merge('ENVIRONNEMENT_SERVICES_COMMUNS' => ' PROD '))).to include('ENVIRONNEMENT_SERVICES_COMMUNS')
      end

      it 'refuses it beside the real one as well' do
        message = refusal_in(only_the_real.merge(fake.index_with { 'valeur' }, 'ENVIRONNEMENT_SERVICES_COMMUNS' => 'prod'))

        expect(message).to include('Le faux FranceConnect+ est déclaré')
      end

      # CA2
      it 'refuses it where the deployment joins an API Particulier other than its staging' do
        message = refusal_in(filled.merge('URL_API_PARTICULIER' => 'https://particulier.api.gouv.fr'))

        expect(message).to include(*fake, 'URL_API_PARTICULIER')
        expect(message).not_to include('ENVIRONNEMENT_SERVICES_COMMUNS')
      end

      # CA3: both markers in the one refusal.
      it 'names every marker of production at once' do
        message = refusal_in(filled.merge('ENVIRONNEMENT_SERVICES_COMMUNS' => 'prod',
          'URL_API_PARTICULIER' => 'https://particulier.api.gouv.fr'))

        expect(message).to include(*fake, 'ENVIRONNEMENT_SERVICES_COMMUNS', 'URL_API_PARTICULIER')
      end

      it 'takes for production an address that only begins like the staging' do
        message = refusal_in(filled.merge('URL_API_PARTICULIER' => "#{Settings::API_PARTICULIER_STAGING}.example.org"))

        expect(message).to include('URL_API_PARTICULIER')
      end

      # CA6 and CA9: acceptance, a development machine and a runner.
      ['', '/'].each do |suffix|
        it "lets the fake be declared on the directories of acceptance and the staging written #{suffix.empty? ? 'bare' : 'with a final slash'}" do
          with_environment(filled.merge('ENVIRONNEMENT_SERVICES_COMMUNS' => 'acc',
            'URL_API_PARTICULIER' => "#{Settings::API_PARTICULIER_STAGING}#{suffix}")) do
            expect { described_class.verify! }.not_to raise_error
          end
        end
      end

      # CA7
      it 'starts a deployment of production that declares the real one alone' do
        with_environment(only_the_real.merge('ENVIRONNEMENT_SERVICES_COMMUNS' => 'prod',
          'URL_API_PARTICULIER' => 'https://particulier.api.gouv.fr')) do
          expect { described_class.verify! }.not_to raise_error
        end
      end

      # The scripts read the staging in the template, the contract in the
      # constant: the two must name the same address.
      it 'holds the staging the template gives URL_API_PARTICULIER' do
        line = Rails.root.join('.env.oots.template').readlines.find { |l| l.start_with?('URL_API_PARTICULIER=') }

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
      with_environment(only_the_real.merge('URL_VRAI_FRANCE_CONNECT' => 'https://auth.test/api/v2/')) do
        expect(described_class.france_connect_instance('real').issuer).to eq('https://auth.test/api/v2')
      end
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
      with_environment(filled.merge(no_proconnect).merge('URL_PROCONNECT' => 'https://auth.test/api/v2')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError) do |refus|
          expect(refus.message).to include('IDENTIFIANT_CLIENT_PROCONNECT', 'SECRET_CLIENT_PROCONNECT')
          expect(refus.message).not_to include('URL_PROCONNECT')
        end
      end
    end

    it 'reads a declaration in full, the issuer without its trailing slash' do
      with_environment(declared.merge('URL_PROCONNECT' => 'https://auth.test/api/v2/')) do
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

        with_environment(filled.merge(no_proconnect).merge('URL_PROCONNECT' => 'https://autre.test/api/v2')) do
          expect(described_class.proconnect_instance.issuer).to eq('https://autre.test/api/v2')
        end
      end

      it 'refuses a declaration the credentials leave with holes, naming what is missing' do
        in_development

        with_environment(filled.merge(no_proconnect)) do
          expect { described_class.verify! }.to raise_error(ConfigurationError) do |refus|
            expect(refus.message).to include('SECRET_CLIENT_PROCONNECT')
            expect(refus.message).not_to include('URL_PROCONNECT')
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
        expect { described_class.verify! }.to raise_error(ConfigurationError, /DOMAINES_AGENTS_PROCONNECT/)
      end
    end

    it 'reads the admitted domains cut at the commas, trimmed and in lower case' do
      with_environment(Settings::AGENT_DOMAINS => ' Numerique.gouv.fr, sous.numerique.gouv.fr ,,') do
        expect(described_class.proconnect_agent_domains).to eq(%w[numerique.gouv.fr sous.numerique.gouv.fr])
      end
    end
  end

  # Each `url` is what the first request of that requester hands to `URI`:
  # refused here, it costs a restart rather than a 500.
  describe 'the evidence requesters a deployment declares' do
    def with_requesters(value, &)
      with_environment(filled.merge(Settings::EVIDENCE_REQUESTERS => value), &)
    end

    it 'refuses them absent or blank, naming the variable' do
      [nil, ''].each do |value|
        with_requesters(value) do
          expect { described_class.verify! }.to raise_error(ConfigurationError, /DONNEES_REQUETEURS/)
        end
      end
    end

    it 'refuses a value that is not an object of objects, naming the variable' do
      ['{"00000000000002":', '[]', '{"00000000000002":"http://web:4000"}'].each do |value|
        with_requesters(value) do
          expect { described_class.verify! }.to raise_error(ConfigurationError, /DONNEES_REQUETEURS ne se lit pas/)
        end
      end
    end

    it 'refuses an url that is no absolute HTTP address naming a host' do
      [nil, '', 'web:3000/demo', '/demo', 'ftp://web/demo', 'http:///demo', 42].each do |url|
        with_requesters(evidence_requesters('00000000000003' => url)) do
          expect { described_class.verify! }.to raise_error(ConfigurationError, /00000000000003/)
        end
      end
    end

    it 'says an absent or empty url is without value' do
      [nil, ''].each do |url|
        with_requesters(evidence_requesters('00000000000003' => url)) do
          expect { described_class.verify! }.to raise_error(ConfigurationError) do |refus|
            expect(refus.message).to include('00000000000003 (« sans valeur »)')
          end
        end
      end
    end

    it 'quotes the url as written, so that a leading space shows' do
      with_requesters(evidence_requesters('00000000000003' => ' http://web:3000/demo')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError) do |refus|
          expect(refus.message).to include('00000000000003 («  http://web:3000/demo »)')
        end
      end
    end

    it 'names every malformed entry at once, and only those' do
      urls = { '00000000000002' => 'web:4000', '00000000000003' => ' http://web:3000/demo',
               '00000000000004' => 'https://demarche.test/demo' }

      with_requesters(evidence_requesters(urls)) do
        expect { described_class.verify! }.to raise_error(ConfigurationError) do |refus|
          expect(refus.message).to include('00000000000002 (« web:4000 »)', '00000000000003')
          expect(refus.message).not_to include('00000000000004')
        end
      end
    end

    it 'accepts the value the template gives a development machine' do
      line = Rails.root.join('.env.oots.template').each_line.find { |l| l.start_with?('DONNEES_REQUETEURS=') }
      value = line.delete_prefix('DONNEES_REQUETEURS=').split(' # ').first

      with_requesters(value) { expect { described_class.verify! }.not_to raise_error }
    end

    it 'accepts an https address, and an empty directory' do
      [evidence_requesters('00000000000003' => 'https://demarche.test'), '{}'].each do |value|
        with_requesters(value) { expect { described_class.verify! }.not_to raise_error }
      end
    end
  end

  describe 'the two expiry intervals' do
    # The switch is posed rather than left absent: the two answer the same, and a
    # rule that only ever meets the absent one proves half of what it says.
    it 'refuses a requester interval shorter than the provider one' do
      inverted = { Settings::TIMEOUT_SWITCH => 'true',
                   'DELAI_EXPIRATION_REQUETEUR_MINUTES' => '2',
                   'DELAI_EXPIRATION_FOURNISSEUR_MINUTES' => '10' }

      with_environment(filled.merge(inverted)) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /chapitre 4\.4/)
      end
    end

    # The condition a stray `>=` in place of `>` would flip: equal leaves the
    # buffer the table spends on transport at zero.
    it 'refuses them equal' do
      with_environment(filled.merge('DELAI_EXPIRATION_FOURNISSEUR_MINUTES' => '6')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /chapitre 4\.4/)
      end
    end

    it 'reads both in minutes' do
      intervals = { 'DELAI_REDIRECTION_FOURNISSEUR_MINUTES' => '16', 'DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES' => '40' }

      with_environment(filled.merge(intervals)) do
        expect(described_class.requester_timeout).to eq(6.minutes)
        expect(described_class.provider_timeout).to eq(5.minutes)
      end
    end

    it 'asks for both while the dispositif applies' do
      with_environment(filled.merge('DELAI_EXPIRATION_REQUETEUR_MINUTES' => nil)) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /DELAI_EXPIRATION_REQUETEUR_MINUTES/)
      end
    end

    # The other half of what the dispositif composes: presence is asked above,
    # format here, and a different rule carries each.
    it 'refuses one that is not a number while the dispositif applies' do
      with_environment(filled.merge('DELAI_EXPIRATION_REQUETEUR_MINUTES' => 'bientôt')) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /DELAI_EXPIRATION_REQUETEUR_MINUTES \(« bientôt »\)/)
      end
    end
  end

  # Chapter 4.4.3 asks the configuration two questions, and this is the first:
  # « The configuration shall control whether timeout handling is provided and,
  # if yes, the maximum duration ».
  describe 'whether timeout handling is provided at all' do
    # A deployment that says nothing is one that wants the behaviour the chapter
    # describes; the switch exists for the deployment that says otherwise.
    it 'is provided when the switch is not set' do
      with_environment(Settings::TIMEOUT_SWITCH => nil) do
        expect(described_class).to be_timeout_enabled
      end
    end

    it 'is provided when the switch says so' do
      with_environment(Settings::TIMEOUT_SWITCH => 'true') do
        expect(described_class).to be_timeout_enabled
      end
    end

    # The shape a deployment actually produces: `.env.oots.template` and the CI
    # script both write the name with nothing after the `=`, where a spec is
    # tempted to test the absent key instead.
    it 'is provided when the switch is posed and left empty' do
      with_environment(Settings::TIMEOUT_SWITCH => '') do
        expect(described_class).to be_timeout_enabled
      end
    end

    it 'is taken away by an explicit false' do
      with_environment(Settings::TIMEOUT_SWITCH => 'false') do
        expect(described_class).not_to be_timeout_enabled
      end
    end

    # Refused where it is written rather than read as a silent yes: France would
    # answer `EDM:ERR:0005` to a correspondent while the deployment believed the
    # dispositif off, which is the opposite of what a control commands.
    it 'refuses a switch that is neither true nor false, naming it' do
      with_environment(filled.merge(Settings::TIMEOUT_SWITCH => '0')) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /AVEC_DELAI_EXPIRATION vaut « 0 »/)
      end
    end

    # The value is compared unstripped, and the padding is what makes the
    # difference: `timeout_enabled?` reads « ` false` » as anything but `false`,
    # so tolerating it here would apply the opposite of what was written.
    it 'refuses a switch padded with a space, which reads as the wrong answer' do
      with_environment(filled.merge(Settings::TIMEOUT_SWITCH => ' false')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /AVEC_DELAI_EXPIRATION/)
      end
    end

    # The refusal belongs to the reader and not to the contract alone: only the
    # web process runs `verify!` (`config.ru`), where the sweep and the answer
    # both read the switch from the worker.
    it 'refuses it at the point of use too, without any contract having run' do
      with_environment(Settings::TIMEOUT_SWITCH => '0') do
        expect { described_class.timeout_enabled? }
          .to raise_error(ConfigurationError, /AVEC_DELAI_EXPIRATION vaut « 0 »/)
      end
    end

    # « and, if yes, the maximum duration »: no dispositif, no duration to ask
    # for, which is what keeps the two intervals out of REQUIRED.
    it 'starts with neither interval configured once the dispositif is off' do
      off = Settings::TIMEOUTS.index_with { nil }.merge(Settings::TIMEOUT_SWITCH => 'false')

      with_environment(filled.merge(off)) do
        expect { described_class.verify! }.not_to raise_error
      end
    end

    # Values a deployment stopped using rather than deleted: refusing to start
    # on two intervals nothing reads would make taking the dispositif away a
    # two-step edit, and the second step easy to forget. Both checks are named
    # — the order and the format — since a different rule carries each.
    it 'ignores residual intervals left in the wrong order' do
      residual = { Settings::TIMEOUT_SWITCH => 'false',
                   'DELAI_EXPIRATION_REQUETEUR_MINUTES' => '2',
                   'DELAI_EXPIRATION_FOURNISSEUR_MINUTES' => '10' }

      with_environment(filled.merge(residual)) do
        expect { described_class.verify! }.not_to raise_error
      end
    end

    it 'ignores a residual interval that is not even a number' do
      residual = { Settings::TIMEOUT_SWITCH => 'false',
                   'DELAI_EXPIRATION_REQUETEUR_MINUTES' => 'bientôt' }

      with_environment(filled.merge(residual)) do
        expect { described_class.verify! }.not_to raise_error
      end
    end
  end

  # Not a timeout of chapter 4.4.3 but a guard against two workers handing the
  # same evidence over, so a deployment configures it either way.
  describe 'the lease on a delivery under way' do
    it 'reads in minutes' do
      with_environment(filled.merge('DELAI_RESERVATION_REMISE_MINUTES' => '6')) do
        expect(described_class.delivery_lease).to eq(6.minutes)
      end
    end

    it 'is asked for even with the dispositif off' do
      off = { Settings::TIMEOUT_SWITCH => 'false', 'DELAI_RESERVATION_REMISE_MINUTES' => nil }

      with_environment(filled.merge(off)) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /DELAI_RESERVATION_REMISE_MINUTES/)
      end
    end
  end

  # T2 and T3 of chapter 4.4.3, which the preview space applies whether or not
  # the timeout dispositif is on: what it keeps of a user cannot outlive them.
  describe 'the two intervals of the preview space' do
    it 'reads both in minutes' do
      intervals = { 'DELAI_REDIRECTION_FOURNISSEUR_MINUTES' => '16', 'DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES' => '40' }

      with_environment(filled.merge(intervals)) do
        expect([described_class.preview_redirection_timeout, described_class.preview_decision_timeout])
          .to eq([16.minutes, 40.minutes])
      end
    end

    it 'asks for them even with the dispositif off' do
      off = { Settings::TIMEOUT_SWITCH => 'false', 'DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES' => nil }

      with_environment(filled.merge(off)) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES/)
      end
    end
  end

  # T2 and T3 of chapter 4.4.3 on the requester side: the return address of
  # chapter 4.9 §5 reads T3 whatever the dispositif, so both are asked for, and
  # ordered, either way.
  describe 'the two intervals of a preview France asked for' do
    it 'reads both in minutes' do
      with_environment(filled) do
        expect([described_class.requester_redirection_timeout, described_class.requester_decision_timeout])
          .to eq([15.minutes, 41.minutes])
      end
    end

    it 'asks for them even with the dispositif off' do
      off = { Settings::TIMEOUT_SWITCH => 'false', 'DELAI_REDIRECTION_REQUETEUR_MINUTES' => nil }

      with_environment(filled.merge(off)) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /DELAI_REDIRECTION_REQUETEUR_MINUTES/)
      end
    end

    # T3 is the requester's to outlast: it waits for the second response.
    it 'refuses a requester T3 no longer than the provider one, naming both' do
      with_environment(filled.merge('DELAI_PREVISUALISATION_REQUETEUR_MINUTES' => '40')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError,
          /DELAI_PREVISUALISATION_REQUETEUR_MINUTES vaut 40 et DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES 40/)
      end
    end

    # T2 the other way round: the provider waits for the second request.
    it 'refuses a provider T2 no longer than the requester one, naming both' do
      with_environment(filled.merge('DELAI_REDIRECTION_FOURNISSEUR_MINUTES' => '15')) do
        expect { described_class.verify! }.to raise_error(ConfigurationError,
          /DELAI_REDIRECTION_FOURNISSEUR_MINUTES vaut 15 et DELAI_REDIRECTION_REQUETEUR_MINUTES 15/)
      end
    end

    it 'orders them even with the dispositif off' do
      off = { Settings::TIMEOUT_SWITCH => 'false', 'DELAI_REDIRECTION_FOURNISSEUR_MINUTES' => '10' }

      with_environment(filled.merge(off)) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /DELAI_REDIRECTION_FOURNISSEUR_MINUTES/)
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
      absent = %w[CLE_CHIFFREMENT_JOURNAL CLE_CHIFFREMENT_DETERMINISTE_JOURNAL SEL_DERIVATION_CLES_JOURNAL]
        .index_with { nil }

      with_environment(absent) do
        expect(described_class.audit_trail_encryption.values).to all(be_nil)
      end
    end

    it 'is guarded by REQUIRED rather than at the point of use' do
      expect(Settings::REQUIRED).to include(
        'CLE_CHIFFREMENT_JOURNAL', 'CLE_CHIFFREMENT_DETERMINISTE_JOURNAL', 'SEL_DERIVATION_CLES_JOURNAL',
      )
    end
  end

  # The reserve of homologation, as a switch: no chapter names it, and the
  # default is the reverse of the timeout one — nothing said keeps the door
  # shut.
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
          .to raise_error(ConfigurationError, /AVEC_REQUETE_PIECE_JUSTIFICATIVE vaut « vrai »/)
      end
    end

    # The value is compared unstripped, and the padding is what makes the
    # difference: « ` true` » reads as anything but `true`, so tolerating it
    # here would keep locked what the deployment meant to open.
    it 'refuses a switch padded with a space, which reads as the wrong answer' do
      with_environment(filled.merge(Settings::EVIDENCE_REQUEST_SWITCH => ' true')) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /AVEC_REQUETE_PIECE_JUSTIFICATIVE/)
      end
    end

    # The refusal belongs to the reader and not to the contract alone, which
    # `config.ru` runs in the web process only.
    it 'refuses it at the point of use too, without any contract having run' do
      with_environment(Settings::EVIDENCE_REQUEST_SWITCH => 'vrai') do
        expect { described_class.evidence_request_enabled? }
          .to raise_error(ConfigurationError, /AVEC_REQUETE_PIECE_JUSTIFICATIVE vaut « vrai »/)
      end
    end

    # What says the rule is the first of `verify!`, rather than leaving it to
    # the position of a line: with the rest of REQUIRED absent, the refusal
    # that comes out still names the switch and not the missing variables.
    it 'names the switch before any of the sets is judged' do
      alone = Settings::REQUIRED.index_with { nil }.merge(Settings::EVIDENCE_REQUEST_SWITCH => 'vrai')

      with_environment(alone) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /AVEC_REQUETE_PIECE_JUSTIFICATIVE vaut « vrai »/)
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

      with_environment('CLE_PRIVEE_JWK_EN_BASE64' => Base64.strict_encode64(jwk.to_json)) do
        expect(described_class.private_key_jwk).to eq(jwk)
      end
    end

    # Read through the accessor and nowhere else: an unset key discovered at
    # the point of use surfaces mid-request, as a deserialisation error nobody
    # can trace back to a missing variable.
    it 'raises a configuration error when unset' do
      with_environment('CLE_PRIVEE_JWK_EN_BASE64' => nil) do
        expect { described_class.private_key_jwk }
          .to raise_error(ConfigurationError, /CLE_PRIVEE_JWK_EN_BASE64/)
      end
    end
  end

  describe '.delivery_signing_key_jwk' do
    it 'decodes the base64-wrapped JWK, distinctly from the key of the beneficiary token' do
      with_environment(
        'CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64' => Base64.strict_encode64({ 'kid' => 'remise' }.to_json),
        'CLE_PRIVEE_JWK_EN_BASE64' => Base64.strict_encode64({ 'kid' => 'jeton' }.to_json),
      ) do
        expect(described_class.delivery_signing_key_jwk).to eq('kid' => 'remise')
        expect(described_class.private_key_jwk).to eq('kid' => 'jeton')
      end
    end

    # CA5 of OOTS-346: refused at startup, by name, like every key.
    it 'is guarded by REQUIRED rather than at the point of use' do
      with_environment(lawful.merge('CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64' => nil)) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64/)
      end
    end
  end

  describe 'the key of the demonstration procedure' do
    it 'decodes the base64-wrapped JWK, distinctly from the key of the beneficiary token' do
      with_environment(
        'CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64' => Base64.strict_encode64({ 'kid' => 'démarche' }.to_json),
        'CLE_PRIVEE_JWK_EN_BASE64' => Base64.strict_encode64({ 'kid' => 'jeton' }.to_json),
      ) do
        expect(described_class.france_connect_private_key_jwk).to eq('kid' => 'démarche')
        expect(described_class.private_key_jwk).to eq('kid' => 'jeton')
      end
    end

    it 'raises a configuration error when unset' do
      with_environment('CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64' => nil) do
        expect { described_class.france_connect_private_key_jwk }
          .to raise_error(ConfigurationError, /CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64/)
      end
    end

    # FranceConnect+ pairs `A256GCM` with these two and no other. Any other
    # value is refused where it can still be corrected: the exchange that would
    # otherwise fail happens inside FranceConnect+, with a user midway through
    # an authentication.
    it 'starts on either algorithm FranceConnect+ accepts' do
      Settings::FRANCE_CONNECT_KEY_ALGORITHMS.each do |algorithm|
        with_environment(lawful.merge('CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64' => france_connect_key(algorithm))) do
          expect { described_class.verify! }.not_to raise_error
        end
      end
    end

    it 'refuses to start on an algorithm FranceConnect+ does not accept' do
      with_environment(lawful.merge('CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64' => france_connect_key('RSA1_5'))) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /RSA1_5/)
      end
    end

    # The beneficiary token the demonstration procedure emits is signed in ES256
    # and in nothing else, and ES256 is defined on P-256 alone: a key of another
    # type is refused where it can still be corrected, rather than at the first
    # signature with a user midway through a request.
    it 'starts on the curve the beneficiary token is signed on' do
      with_environment(lawful) do
        expect { described_class.verify! }.not_to raise_error
      end
    end

    it 'refuses to start on a key that is not on that curve' do
      with_environment(lawful.merge('CLE_PRIVEE_JWK_SIGNATURE_DEMARCHE_EN_BASE64' => demo_signing_key(crv: 'P-384'))) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /P-384/)
      end
    end

    # Une clé JWK ne porte `crv` que si on l'y écrit : absent, le refus doit
    # nommer un membre à ajouter plutôt qu'une valeur à récrire, et les deux se
    # corrigent différemment.
    it 'refuses to start on a signing key that declares no curve at all' do
      with_environment(lawful.merge('CLE_PRIVEE_JWK_SIGNATURE_DEMARCHE_EN_BASE64' => demo_signing_key(crv: nil))) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /sans valeur/)
      end
    end

    # The delivery of the evidence is signed in ES256 too, with a key of its own.
    it 'refuses to start on a delivery signing key that is not on that curve, naming it' do
      with_environment(lawful.merge('CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64' => demo_signing_key(crv: 'P-384'))) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64 .*P-384/)
      end
    end

    # A public key passes the curve and signs nothing: refused here rather than
    # at the first delivery.
    it 'refuses to start on a signing key that carries no private scalar' do
      with_environment(lawful.merge('CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64' => demo_signing_key(private: false))) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64 .*clé privée EC/)
      end
    end

    it 'refuses to start on a signing key whose point is not on the curve' do
      off_curve = JSON.parse(Base64.decode64(demo_signing_key)).merge('y' => Base64.urlsafe_encode64("\x02" * 32, padding: false))

      with_environment(lawful.merge('CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64' => Base64.strict_encode64(off_curve.to_json))) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64 .*clé privée EC/)
      end
    end

    it 'names both signing keys at once when both are off the curve' do
      off = demo_signing_key(crv: 'P-384')

      with_environment(lawful.merge('CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64' => off,
        'CLE_PRIVEE_JWK_SIGNATURE_DEMARCHE_EN_BASE64' => off)) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64.*CLE_PRIVEE_JWK_SIGNATURE_DEMARCHE_EN_BASE64/)
      end
    end

    it 'refuses to start on a signing key that is not a key at all' do
      with_environment(lawful.merge('CLE_PRIVEE_JWK_SIGNATURE_DEMARCHE_EN_BASE64' => 'pas du base64 de JSON')) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /CLE_PRIVEE_JWK_SIGNATURE_DEMARCHE_EN_BASE64/)
      end
    end

    # A JWK carries no `alg` of its own accord: absent, FranceConnect+ has
    # nothing to pick, and the refusal names a member to add rather than a value
    # to rewrite — the two mistakes are corrected differently.
    it 'refuses to start on a key that declares no algorithm at all' do
      key = Base64.strict_encode64({ kty: 'RSA', use: 'enc' }.to_json)

      with_environment(lawful.merge('CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64' => key)) do
        expect { described_class.verify! }.to raise_error(ConfigurationError, /ne déclare aucun algorithme/)
      end
    end

    # Filled but meaningless passes the presence check, and would only fail when
    # FranceConnect+ comes to read the key set.
    it 'refuses to start on a value that decodes to no key at all' do
      with_environment(lawful.merge('CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64' => 'pas une clé')) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64/)
      end
    end

    # The other way to decode to no key: valid JSON that is not an object. It
    # never reaches the `JSON::ParserError` the rescue catches, and is refused
    # by the guard on the parsed value instead.
    it 'refuses to start on a value that decodes to JSON but not to an object' do
      with_environment(lawful.merge('CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64' => Base64.strict_encode64('[1,2,3]'))) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64/)
      end
    end

    # The rule above runs after `reject_unless_present`, so an absent variable
    # must come back named by that one rather than as an unreadable key.
    it 'names the variable when it is absent altogether' do
      with_environment(lawful.merge('CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64' => nil)) do
        expect { described_class.verify! }
          .to raise_error(ConfigurationError, /obligatoires absentes ou vides.*CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64/)
      end
    end
  end

  describe '.french_provider_identity' do
    it 'reads the identifier, its scheme and the name together' do
      with_environment('IDENTIFIANT_FOURNISSEUR_FRANCAIS' => '00000000-0000-0000-0000-000000000000',
        'TYPE_IDENTIFIANT_FOURNISSEUR_FRANCAIS' => 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR',
        'NOM_FOURNISSEUR_FRANCAIS' => 'FR - Test Evidence Provider') do
        expect(described_class.french_provider_identity)
          .to eq(id: '00000000-0000-0000-0000-000000000000',
            type_id: 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR', name: 'FR - Test Evidence Provider')
      end
    end
  end

  describe '.lcm_authority' do
    it 'reads the authority under one of the two schemes chapter 3.6.3 §3.6 admits' do
      with_environment('IDENTIFIANT_AUTORITE_LCM' => '13002526500013', 'TYPE_IDENTIFIANT_AUTORITE_LCM' => 'urn:cef.eu:names:identifier:EAS:0009') do
        expect(described_class.lcm_authority).to eq(id: '13002526500013', type_id: 'urn:cef.eu:names:identifier:EAS:0009')
      end
    end

    it 'refuses any other scheme, naming the variable' do
      with_environment('IDENTIFIANT_AUTORITE_LCM' => 'FR', 'TYPE_IDENTIFIANT_AUTORITE_LCM' => 'urn:example:autorite') do
        expect { described_class.lcm_authority }.to raise_error(ConfigurationError, /TYPE_IDENTIFIANT_AUTORITE_LCM.*3\.6\.3/)
      end
    end
  end

  describe '.lcm_response_timeout' do
    it 'reads minutes, and refuses what is not a whole number' do
      with_environment('DELAI_REPONSE_LCM_MINUTES' => '45') { expect(described_class.lcm_response_timeout).to eq(45.minutes) }
      with_environment('DELAI_REPONSE_LCM_MINUTES' => 'bientôt') do
        expect { described_class.lcm_response_timeout }.to raise_error(ConfigurationError, /DELAI_REPONSE_LCM_MINUTES/)
      end
    end
  end

  describe '.domibus_base_url' do
    # Memoising this at load time would freeze it for the life of the
    # process, and no change of environment could be picked up without a
    # restart.
    it 'is read at each call, never memoised' do
      with_environment('URL_BASE_DOMIBUS' => 'http://premier:8080/domibus') do
        expect(described_class.domibus_base_url).to eq('http://premier:8080/domibus')
      end

      with_environment('URL_BASE_DOMIBUS' => 'http://second:8080/domibus') do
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
          expect { described_class.application_database_role }.to raise_error(ConfigurationError, /BASE_DE_DONNEES/)
        end
      end
    end
  end

  describe '.resolution_rate_limit' do
    it 'reads the calls a client address may make in a minute' do
      with_environment(filled.merge('DEBIT_MAX_RESOLUTION_PAR_MINUTE' => '60')) do
        expect(described_class.resolution_rate_limit).to eq(60)
      end
    end
  end

  describe '.permitted_host?' do
    let(:requesters) { { '00000000000003' => { 'nom' => 'Démarche', 'url' => 'http://demarche.example/demo' } } }

    around do |example|
      with_environment('URL_OOTS_FRANCE' => 'https://oots.example',
        'DONNEES_REQUETEURS' => requesters.to_json) { example.run }
    end

    it 'admits the host of URL_OOTS_FRANCE, with or without a port, whatever its case' do
      expect(described_class.permitted_host?('oots.example')).to be(true)
      expect(described_class.permitted_host?('oots.example:443')).to be(true)
      expect(described_class.permitted_host?('OOTS.example')).to be(true)
    end

    it "admits the host of a requester's url" do
      expect(described_class.permitted_host?('demarche.example:3000')).to be(true)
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
      with_environment('URL_BASE_EVIDENCE_BROKER' => 'http://web:4001/eb',
        'URL_BASE_DATA_SERVICE_DIRECTORY' => 'http://web:4001/dsd') do
        expect(described_class.common_services_base_url('dsd')).to eq('http://web:4001/dsd')
      end
    end

    # Nil and not a configuration error: the NAPTR record is what names the
    # instance when nothing else does.
    it 'is nil when the variable is unset' do
      with_environment('URL_BASE_EVIDENCE_BROKER' => nil) do
        expect(described_class.common_services_base_url('eb')).to be_nil
      end
    end

    it 'is nil when the variable is blank' do
      with_environment('URL_BASE_EVIDENCE_BROKER' => '   ') do
        expect(described_class.common_services_base_url('eb')).to be_nil
      end
    end
  end
end
