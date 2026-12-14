COMPOSE = docker compose
# `-T` and not a bare `exec`: without it Docker demands a terminal, and the CI
# runner has none. It costs nothing where one exists.
IN_WEB = $(COMPOSE) exec -T web bundle exec

.DEFAULT_GOAL = help
.PHONY: help setup update upgrade-postgres rollback backup restore update-certifs check-env check-secrets database database-test up domibus down test cucumber lint lint-fix i18n security e2e schematron discovery assets console shell logs logs-domibus

help:
	@grep -hE '^[a-z0-9-]+:.*##' $(MAKEFILE_LIST) | sed 's/:.*##/\t/' | expand -t 16

setup: ## Install from a fresh clone: env files, databases, configured gateway
	scripts/setup.sh

# For a server: pull, checks, image, schema, assets, restart. `make setup` is
# the first install, this the next ones.
update: ## Update a running server: pull, checks, image, migrations — service stopped and backed up first when there are any —, assets, restart
	scripts/update_server.sh

upgrade-postgres: ## Move the application's database to the major version of PostgreSQL docker-compose.yml names, old cluster kept aside — `make update` plays it on a server
	scripts/upgrade_postgres.sh

rollback: ## Bring the server back to the version before the last `make update`, database untouched
	scripts/rollback_server.sh

backup: ## Back up both databases, ./domibus, ./nginx and the override into sauvegardes/<date>, never a .env*
	scripts/backup_server.sh

restore: ## Restore SAUVEGARDE=<name>, whole or SEULEMENT=application, overwriting what ECRASER="application passerelle" names
	@SEULEMENT="$(SEULEMENT)" ECRASER="$(ECRASER)" scripts/restore_server.sh "$(SAUVEGARDE)"

# The files the Technical Support Dashboard published stay wherever the
# operator downloaded them: the script copies them under domibus/, which
# .gitignore keeps local.
update-certifs: ## Update the gateway's PMode and truststore from the Technical Support Dashboard, and our certificate if it changed — asks which
	@CLE="$(CLE)" CERTIFICAT="$(CERTIFICAT)" CHAINE="$(CHAINE)" scripts/update_certificates.sh "$(PMODE)" "$(TRUSTSTORE)"

check-env: ## What the templates declare, against what the .env* files carry
	scripts/check_environment.sh

# Neither chained to `check-env` nor run by `make setup`: what `make setup`
# writes are the templates' own values, so this check would fail on every
# development machine, every time. A deployment replays it on its own.
check-secrets: ## What a deployment carries as secrets, against the development values of the templates
	scripts/check_secrets.sh

# The owner runs both tasks, alone able to change the schema and to declare the
# role: `run` replaces the service's command, so `bin/database_role` is not
# sourced. The privileges are replayed after the migrations, for the reason
# lib/database_privileges.rb gives.
database: ## Create, migrate and seed the development database if new, grant the application role its privileges, register the demonstration
	scripts/start_postgres.sh
	$(COMPOSE) run --rm --no-deps web bundle exec rails db:prepare db:privileges demo:register

database-test: ## Recreate the test database from db/schema.rb
	scripts/start_postgres.sh
	$(COMPOSE) run --rm --no-deps test bundle exec rails db:test:prepare

# The gateway's bind mount must exist before `depends_on` starts it: see
# `domibus` below.
up: database ## Run the application: server, background worker, fake FranceConnect+, database, gateway
	mkdir -p domibus
	$(COMPOSE) up web worker fake-france-connect

# Same order as scripts/setup.sh, and for the same reasons: `depends_on` only
# orders container startup, so the gateway would meet a database still creating
# itself; and the daemon cannot create the bind mount under a VM with a shared
# filesystem. The gateway logs nothing to the terminal (logging driver `none`),
# so a foreground `up` would look hung for the minutes Tomcat spends deploying.
domibus: ## Run the gateway alone, and wait until its console answers
	mkdir -p domibus
	$(COMPOSE) up --detach mysql
	scripts/ci/wait_for_mysql.sh
	$(COMPOSE) up --detach domibus
	scripts/ci/wait_for_domibus.sh

down: ## Stop everything, keeping the volumes
	$(COMPOSE) down

# `run` and not `up`: `up` exits 0 whatever the container returned, so a red
# suite would look green to whoever reads only the exit status.
test: database-test ## RuboCop then RSpec, in Docker
	$(COMPOSE) run --rm test

# What `make test` does not play, and CI does: the scenarios of the default
# Cucumber profile, among them the ones a browser drives. That browser lives in
# the image, so this runs in a container like everything else — see
# docs/test_e2e.md.
cucumber: database-test ## The Cucumber scenarios of the default profile, browser included
	$(COMPOSE) run --rm test bundle exec cucumber

lint: ## RuboCop alone
	$(IN_WEB) rubocop

lint-fix: ## RuboCop, autocorrecting what is safe to autocorrect
	$(IN_WEB) rubocop -a

i18n: ## Le fr.yml et le en.yml, contre ce que le code réclame (ni `normalize` ni `health` : voir config/i18n-tasks.yml)
	$(IN_WEB) i18n-tasks missing
	$(IN_WEB) i18n-tasks unused

# The commands `security.yml` runs. `run` and not `exec`: they read the tree
# and the lockfile, and need neither the stack nor a database.
security: ## The three commands of security.yml, in Docker, in turn
	$(COMPOSE) run --rm --no-deps web bin/brakeman --no-pager
	$(COMPOSE) run --rm --no-deps web bin/bundler-audit check --update
	$(COMPOSE) run --rm --no-deps web bin/importmap audit

e2e: ## Cucumber through a real Domibus — needs the stack up, see docs/test_e2e.md
	$(IN_WEB) cucumber --profile bout_en_bout

# Propshaft serves assets from source in development and test, and not at all
# in production: without this, the pages there arrive with no stylesheet. The
# files land in the repository, which the composition mounts over the image —
# so baking them into the image at build time would achieve nothing.
assets: ## Compile the stylesheets and scripts production needs
	$(COMPOSE) run --rm --no-deps -e RAILS_ENV=production -e SECRET_KEY_BASE_DUMMY=1 web \
		bundle exec rails assets:precompile

# Both lines, each judged by the rules of its own tag: France writes 2.0 to the
# correspondents that declare it and 1.2 to those that stayed there, and a run
# on one tag says nothing of the other.
schematron: ## The messages we produce, against the rules published with the TDD
	scripts/validate_schematron.sh 2.0.1
	scripts/validate_schematron.sh 1.2.5

# Without the stack: the lookups go through the container's resolver, the one
# the application queries the directories with.
discovery: ## Resolve every country's Common Services discovery records, acceptance and production, and print the table
	$(COMPOSE) run --rm --no-deps web bundle exec rake oots:discovery

console: ## A Rails console in the running server
	$(COMPOSE) exec web bundle exec rails console

shell: ## A shell in the running server
	$(COMPOSE) exec web bash

logs: ## Follow the server and worker logs
	$(COMPOSE) logs -f web worker

logs-domibus: ## Follow the gateway logs, which `docker compose logs` cannot show
	scripts/domibus_logs.sh
