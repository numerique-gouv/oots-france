require 'cucumber/rails'
require 'webrick'

ActionController::Base.allow_rescue = false

# The floor these scenarios read through `Settings`, which Cucumber finds
# nowhere else: it loads nothing from `spec/`, where
# `spec/support/test_environment.rb` gives the unit suite the same. `tests.yml`
# plays them on a bare runner, with no `.env` at all.
#
# Of the three, only the country code announces its own absence — `Exchange`
# reads it to say which of its two countries is which, and nothing catches
# that. The two the code list reads are swallowed instead: `CodeListClient`
# answers any failure with an empty list, a configuration error included, so
# the page renders under « Aucun label » and the scenario fails on what it
# displays rather than on what is missing.
#
# In a hook, and tagged, rather than at load: posted for every profile, a
# default would stand in for a `.env.oots` line that is simply absent, and
# `make e2e` would run against a test value taking it for the real one.
Before('not @bout_en_bout') do
  # The ProConnect the console opens through, and the domain it admits: the
  # login page offers its button only when one is declared, and a scenario
  # that signs in replaces these with `ProConnectStubs` on `Settings`.
  ENV['URL_PROCONNECT'] = ENV['URL_PROCONNECT'].presence || ProConnectStubs::ISSUER
  ENV['IDENTIFIANT_CLIENT_PROCONNECT'] = ENV['IDENTIFIANT_CLIENT_PROCONNECT'].presence || ProConnectStubs::CLIENT_ID
  ENV['SECRET_CLIENT_PROCONNECT'] = ENV['SECRET_CLIENT_PROCONNECT'].presence || ProConnectStubs::CLIENT_SECRET
  # Pinned rather than defaulted: the scenarios name the domain on the page,
  # and a development machine may admit others.
  ENV['DOMAINES_AGENTS_PROCONNECT'] = 'numerique.gouv.fr'
  # The captures the scenarios are served were taken on acceptance, and the
  # certificates an answer is verified against depend on the environment.
  ENV['ENVIRONNEMENT_SERVICES_COMMUNS'] = ENV['ENVIRONNEMENT_SERVICES_COMMUNS'].presence || 'acc'
  # Read by every registration saved, which checks the host of its two
  # addresses only where this deployment runs over TLS: the value
  # `spec/support/test_environment.rb` gives RSpec, which the doubles of
  # FranceConnect+ replace on `Settings` where a scenario mounts them.
  ENV['URL_OOTS_FRANCE'] = ENV['URL_OOTS_FRANCE'].presence || 'http://localhost:3000'
end

# What the demonstration procedure reads on the way to the contract, and which
# nothing else in the suite supplies: the scenarios played in a browser are the
# first of this profile to ask for a document, so they are the first to reach
# `Demo::RequestEvidence` and `Demo::BeneficiaryTokenWriter` at all.
#
# These four and no more — the two SIRETs, the console's and the public
# entrance's, and the two signing keys. Of everything `Settings::REQUIRED` names,
# the rest is either forced on `Settings` by the doubles of FranceConnect+ (the issuer, the
# credentials, the decryption key, and `URL_OOTS_FRANCE`, which every double of
# the contract is mounted on), posted above, given to the job by `tests.yml`
# because the framework reads it while booting (the three journal keys and the
# retention), or on the Domibus path no scenario of this profile walks.
#
# `presence` and not `||=`, as `features/support/directory_stubs.rb` already
# has it: a variable declared empty is what `Settings` refuses, and an empty
# string is not `nil`. A real value still wins.
Before('not @bout_en_bout') do
  # The SIRET the procedure is declared under in `DONNEES_REQUETEURS`, named in
  # the `iss` of its tokens. The same test value `spec/support/test_environment.rb` gives
  # RSpec and `scripts/ci/prepare_environment.sh` writes for the stack.
  ENV['IDENTIFIANT_REQUETEUR_DEMARCHE'] =
    ENV['IDENTIFIANT_REQUETEUR_DEMARCHE'].presence || '00000000000003'
  ENV['IDENTIFIANT_REQUETEUR_DEMONSTRATION_PUBLIQUE'] =
    ENV['IDENTIFIANT_REQUETEUR_DEMONSTRATION_PUBLIQUE'].presence || '00000000000004'

  # The keys the procedure signs its beneficiary token with and the delivery
  # is signed with. Drawn rather than pinned, and EC ones: both sign in ES256.
  # Drawn once — the assignment makes the next scenario find them already there.
  Settings::SIGNING_KEYS.each do |name|
    ENV[name] = ENV[name].presence || Base64.strict_encode64(
      JWT::JWK.new(OpenSSL::PKey::EC.generate('prime256v1')).export(include_private: true).to_json,
    )
  end
end

# No transaction around a scenario, because the `bout_en_bout` ones cannot have
# one: they drive a server and a background worker that run in their own
# processes, and a transaction held here would hide from them everything it
# wrote. What the administration scenarios write is undone by DatabaseCleaner,
# which `cucumber-rails` installs by default and which nothing here disables.
Cucumber::Rails::World.use_transactional_tests = false

Before('@bout_en_bout') do
  variables = %w[URL_OOTS_FRANCE DONNEES_REQUETEURS]
  variables.each do |variable|
    next if ENV[variable].present?

    raise "#{variable} n'est pas renseignée : ces scénarios s'exécutent dans le conteneur `web`, " \
          'via `make e2e`.'
  end

  raise 'AVEC_REQUETE_PIECE_JUSTIFICATIVE ne vaut pas true : la route répondrait 501.' unless Settings.evidence_request_enabled?

  # The mirror of the check above: these two must be *empty*, since a filled one
  # replaces the DNS discovery these scenarios exist to exercise. An `.env.oots`
  # predating the removal of the directory double still names a server nothing
  # starts any more, and the scenario would fail on a connection error naming a
  # host rather than on this.
  Settings::COMMON_SERVICES_BASE_URLS.each_value do |variable|
    next if ENV[variable].blank?

    raise "#{variable} est renseignée : ces scénarios interrogent les vrais annuaires, " \
          'et une adresse explicite court-circuite la découverte DNS. Voir docs/test_e2e.md.'
  end
end

After('@bout_en_bout') do
  @fake_requester&.stop
end

# The fake FranceConnect+ is a role of the suite, not a step's doing: it is
# started once for the whole run, beside the scenarios, as the fake requester
# and the fake correspondent are mounted beside theirs.
#
# Two conditions, and neither is decoration. `URL_FAUX_FRANCE_CONNECT` absent,
# nothing starts: the default profile plays on a bare runner with no `.env` at
# all. Something already answering there, nothing starts either: the day the
# local stack runs the fake as a service of its own (OOTS-192), the scenarios
# drive that one rather than starting a second on a port already taken.
BeforeAll do
  # `webmock/cucumber` intercepts from the moment it loads, and this hook runs
  # before any scenario has settled which regime applies: probing the address
  # would raise rather than answer. Each scenario re-establishes its own regime
  # in `features/support/webmock.rb`, so taking it off here settles nothing for
  # them.
  WebMock.disable!

  issuer = ENV.fetch('URL_FAUX_FRANCE_CONNECT', nil)

  unless issuer.blank? || FakeFranceConnect::Runner.answering?(issuer)
    FakeFranceConnect.running = FakeFranceConnect::Runner.new(
      issuer: issuer, procedure_url: ENV.fetch('URL_OOTS_FRANCE'),
    ).start
  end
end

AfterAll do
  FakeFranceConnect.running&.stop
end
