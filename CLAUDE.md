# CLAUDE.md — Guidelines for LLM agents

## Read this first

- [docs/oots_context.md](docs/oots_context.md) — what OOTS is, what this app does, code map, project status. **Read it before touching any code**: OOTS is a spec-driven system and most design decisions come from the EU Technical Design Documents (TDD), not from local preference.
- [docs/glossaire.md](docs/glossaire.md) — every acronym and domain term in one sentence each (DSD, EDM, ebMS3, *requêteur*, *bouchon*…), with the class that represents it. **Look a word up here rather than guessing from context**, and define no term anywhere else.
- [docs/domibus_context.md](docs/domibus_context.md) — the eDelivery gateway (Domibus) this app talks to, and how the app drives it.
- [README.md](README.md) — step-by-step local environment setup.
- [docs/test_e2e.md](docs/test_e2e.md) — the end-to-end scenario through Domibus: run it after any change to the ebMS payloads or the Domibus plumbing, since the RSpec suite mocks the transport away entirely.

## This repository implements the TDD. It does not invent

Where the [Technical Design Documents](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/overview) speak, the code does what they say. Where they are silent, a change is justified by whom it serves, the user or the operator. A behaviour nobody needs still has a cost.

**Read them often, more often than feels necessary**: before designing, before naming, before deciding a shape, and again when a reviewer's question has no answer in the code. They are online and free, and one fetch settles what an hour of reasoning cannot. Never argue from what the repository already contains: it may be wrong. Read the chapter.

> [!IMPORTANT]
> **The TDD decide wherever they speak. Where they are silent, that forbids nothing.** A change they cover cites its chapter; one they do not names whom it serves. Before inventing a behaviour for a real constraint, read them: the answer is often there in a form nobody guessed — an asynchronous exchange asks for correlation by `ConversationId`, not for a waiting screen.

**Inventing** — a technical constraint turned into a user-visible behaviour, or a protocol behaviour guessed where a chapter settles it. **Reconducting** — carrying a behaviour forward because the application this one replaces had it, without checking that anyone needs it.

**The same discipline applies to every dependency, not only to the TDD.** What Domibus, eDelivery or a Commission directory does is settled by **its published documentation and its source**, never by memory and never by inference from a local experiment. Read the doc first; read the code when the doc is silent — Domibus is open, and its behaviour is often only in there. An experiment then *confirms* what one has read; it is a poor way to *discover* it, because it shows one version's behaviour on one configuration and says nothing about what is guaranteed.

Most of what this application does happens between machines: a French service provider calls it, it exchanges ebMS messages with a foreign correspondent, it answers the provider. The pages it renders today:

- the *Preview Space* of [chapter 4.9](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935), which France serves as a provider under `/previsualisation/<version>/`; its return address `/retour/` renders no page, it redirects to the portal or refuses in plain text;
- the operator console of [docs/espace_administration.md](docs/espace_administration.md), for the team that runs the deployment;
- the public site, for the French administrations that may join: its front page, its page of available evidence (`/justificatifs_disponibles`, read from a copy of the production directories), its onboarding page (`/raccorder`, what a French service provider gathers before connecting a procedure, and how the connection goes), its developer pages (`/developpeurs`, a quick start to a first test evidence, and its integration guide `/developpeurs/integration`) and its service provider space (`/espace-fournisseur`, where an agent the team named on a registration amends what it declares);
- the public demonstration procedure under `/demonstration`, where those administrations and their European counterparts play a user under an identity of either FranceConnect+ the deployment declares: a fictitious one from the fake, or their own through the real one.

A user of a real procedure reaches its procedure portal, which calls this component, or frames the request card served under `/card/v1/`: the card of the demonstration, placed in the portal's page by a loader, and a client of the requester contract and of nothing else.

## Documentation: one fact, one place

Each piece of information has a single owning document; everything else links to it. Do not restate content across files — duplicated docs drift apart and double the maintenance cost.

| Topic | Owner |
| --- | --- |
| OOTS ecosystem, specs (TDD), four-corner model, code map | `docs/oots_context.md` |
| The requester contract a French service provider programs against: routes, parameters, answers, refusals, the two tokens and the delivery — an OpenAPI 3.1 description in French, served at `/api/v1/openapi.json` and rendered at `/api/docs`. `docs/oots_context.md` keeps how the requests are processed, and the chapters behind it | `docs/openapi.yml` |
| Vocabulary: what an acronym or a domain term means, and the class that represents it | `docs/glossaire.md` |
| Macro state of TDD conformance: the chapter-by-chapter inventory, and the Linear project tracking each gap. Tasks, their order and their dependencies live in Linear, not here | `docs/reste_à_faire.md` |
| TDD versioning, version negotiation, v1.x → v2.0 migration, which version to target | `docs/versions_tdd.md` |
| Where to find what in the TDD: chapter map with links, where the machine-readable artefacts live, the fixed values (query IDs, DNS template, ebMS constants) | `docs/carte_des_tdd.md` |
| OOTS code published elsewhere: the Commission's own implementations, other Member States' repositories, reusable third-party components, and what each is worth | `docs/implementations_europeennes.md` |
| Domibus concepts, the example PMode, how the app calls it, local-setup specifics | `docs/domibus_context.md` |
| Where the user's identity comes from: what the TDD expect of the eIDAS authentication, and FranceConnect+ as the only way to the French eIDAS node — habilitation, the URLs to declare, the OpenID Connect profile, the claims a European user yields, the sandbox | `docs/eidas_context.md` |
| Domibus versioning: which tag actually works, how to read its admin routes from source, what comes next | `docs/versions_domibus.md` |
| The end-to-end scenario through Domibus (how to run it, what it exercises, troubleshooting) | `docs/test_e2e.md` |
| The Commission's Testing Services: the ITB test platform, the online validator, the mocked directories, the AS4 and LCM test components, and what can (and cannot) be submitted to them | `docs/testing_services.md` |
| The test identities other Member States provide, to sign in on their side when the demonstration procedure requests evidence from them in acceptance | `docs/testing_identities.md` |
| Installation and configuration steps, including `scripts/configure_domibus.sh` | `README.md` |
| Deploying on a server: machine sizing, the order of operations and what each one freezes, the HTTPS front, what to firewall and back up, how to update | `docs/deploiement.md` |
| Configuring Domibus by hand in its admin console (Plugin User, keystores, PMode, admin accounts) | `docs/configurer_domibus_via_l_interface.md` |
| Publishing to the Common Services by hand in the Common Services Administration Tool, screen by screen: evidence type, evidence type list, data service, how to verify each, how to guide someone through it | `docs/configurer_les_annuaires_via_l_interface.md` |
| The Node kit: its methods, its commands, what each answers, its two example servers | `kits/node/README.md` |
| The operator console: what it shows, what it deliberately does not, the DSFR wiring, and the account that opens it; the service provider space, and the agents named to open it | `docs/espace_administration.md` |
| The exchange log of article 17: what is recorded and where, the encryption and retention of personal data, how to read it back | `docs/journal_des_echanges.md` |
| France's declaration to the directories and its combined LCM submission | `docs/declaration_francaise.md` |
| The TLS profile the outgoing clients actually use towards the Common Services, confronted requirement by requirement with chapter 3.7: versions, cipher suites, key exchange groups, mutual TLS, the load the client puts on the directories, DNSSEC | `docs/securite_transport.md` |
| Agent conventions and workflow | this file |
| What each versioned skill does, and what stays local under `.claude/` | this file, section [What lives in `.claude/`](#what-lives-in-claude) |

When adding documentation, extend the owning file rather than repeating it elsewhere; if two files must mention the same thing, the non-owner keeps one sentence and a link.

**Always hyperlink external references.** Naming a specification, a regulation, a standard or an external tool without a link forces the reader to go searching. Link on first mention (TDD chapters, EU regulations, OASIS specs, RFCs, Domibus guides), and check the URL actually resolves before committing — the Commission's wiki reorganises its page IDs regularly.

**Warnings, gotchas and TODOs go in GitHub alert blocks**, the syntax the README already uses — never as plain prose the reader can skim past:

```md
> [!IMPORTANT]
> Le système n'est pas homologué : ne pas activer le requêtage en production.
```

Keep them rare enough to stay meaningful, and put the actionable consequence in the first sentence.

**Never hard-wrap markdown prose.** One paragraph is one line, however long; the editor wraps it. Do not reflow a paragraph to 80 columns — that convention was dropped deliberately, because every edit then forced a manual reflow of the whole paragraph. This applies to prose, list items and blockquotes alike; code blocks and tables keep their own line structure.

## Language: English code, French prose

**Code, identifiers and comments are written in English; documentation, commit messages and Cucumber scenarios stay in French.**

The domain gains from it. The vocabulary of the TDD *is* English: `EvidenceRequester`, `NaturalPerson`, `ProcedureCode` are not translations of French names, they are the terms the specifications and the EDM elements themselves use. The ubiquitous language is the one of the source.

**Environment variables and the variables of the scripts are identifiers too**: a variable a `.env*.template` declares takes the words of the code that reads it (`OOTS_FRANCE_URL`, read by `Settings.oots_france_url`), what one passes to a script or to `make` is English (`make restore BACKUP=…`), and so are the variables and functions inside `scripts/`. The comments of the templates, like the messages the scripts print, stay in French. Only what a third party names keeps its name (`MYSQL_PASSWORD`), and so do the keys of `sauvegardes/.mise-a-jour`, which one version of a script leaves for another to read on a server.

The glossary in [docs/glossaire.md](docs/glossaire.md) maps each TDD term to the class that represents it. Read it before naming anything new, and add the entry there when a change introduces a term — nowhere else defines vocabulary. A term the glossary defines is written in full everywhere — code, docs, PR, tickets, scripts: *Technical Support Dashboard*, never « le dashboard », which is a synonym the glossary does not know.

**Everything a program names is English, the requester contract and the Node kit included**: routes, JSON fields, query and path parameters, token claims, refusal codes and enumeration values; the kit's package, commands, options, methods, error codes and files, and the comments of its source and of its two example servers; the request card's element, attributes, messages and events. What a person reads of them stays French — the descriptions of `docs/openapi.yml`, the kit's README, what its command prints and the messages of the errors it raises. Two kinds of address keep their French all the same:

- **The address of a page a person opens, and every address under it** — `/developpeurs`, `/demonstration/…/cartes`, the segments of `/admin`. Under such a page, a path only a machine reads is English, such as the token route `…/cards/:requirement/token` of the demonstration.
- **The eight addresses declared to FranceConnect+ and ProConnect** — the seven return addresses `…/retour_connexion` and `…/retour_deconnexion`, and the key set `/demo/franceconnect/cles_publiques` —, because renaming one costs a fresh declaration, by hand, at both third parties for every deployment. Their actions and route names are English nonetheless.

Cucumber scenarios stay in French (`# language: fr`), like those of `data_pass`: they address the business and belong to the documentation. Their step definitions are code, and are English.

### A text a human reads sounds like a human wrote it

**Before writing a sentence a person reads — a locale, a doc, a page, a mockup, a PR, an issue, a report — read [`.claude/rules/textes.md`](.claude/rules/textes.md)**: the common word, never the literary one (« Générez votre clé », not « Engendrez »).

### A scenario is read by someone who will not read the code

**Before writing or reviewing a scenario or a step, read [`.claude/rules/scenarios.md`](.claude/rules/scenarios.md).** Claude Code loads both rules on its own only when a file they cover is opened, never through `sed -i` nor a diff; a PR, an issue or a report opens none.

### Every word a human reads lives in `config/locales/fr.yml` and `config/locales/en.yml`

Not one sentence remains in `app/` — the operator console, the landing page, the flash messages and the exception messages alike, since the last of those reach a screen through `error_description` and the alerts of the directory pages. A literal in a template is a regression.

**The two files have the same keys**, one per language: every page a browser reads is rendered in the language its header's selector chose — French unless the reader chose English, except on the preview space, which without a choice follows the browser's `Accept-Language` and falls back on English (`PreviewSpaceLanguage`) — through `ChosenLanguage`. `fr.yml` is the reference and alone has the comments; `en.yml` has the English of each key and nothing else. A key is added to both in the same commit. What reaches a machine or the log does not follow the reader: the messages, the requester's contract and the application log stay in the default locale — `LogLine.t` writes a log line, and `ErrorResponseBuilder` reads the two variants of its preview description, each already in its own language, under `I18n.default_locale`.

**A key is the path, under `app/`, of the thing that says the string** — `views/` and the extension dropped, the `_` of a partial and the `concerns/` segment dropped — followed by the name of what the string *is*: `admin.journal.exchanges.index.empty`, `components.pagination.previous`, `parsers.slot_reading.missing`, `clients.beneficiary_token.invalid`. From the key one finds the file, and from the file one derives the prefix. A string several templates share sits one level above them, where `count` and `statuses` already do. Keys are absolute, `Rails/I18nLazyLookup` being off.

Three rules cover the cases that bite:

- **Prose that contains markup takes a key suffixed `_html`**, and the markup lives in the translation — the emphasis belongs to the sentence, and whoever rewrites it must be able to move it. What varies is interpolated: `t('…lead_html', country: link_to(…))` renders the link and escapes everything else. Never `.html_safe`, never `raw`, and never the address of a link — an URL is not a word.
- **A translated fragment is never concatenated.** The glue — a space, a comma, an agreement — belongs inside the key, or the sentence cannot be read anywhere.
- **Where an object cannot know what it is called, the caller passes a symbol and the callee translates it**: `validate!(:requester)`, `require_content(value, 'parsers.…')`, `abandon_exchange(error, :unreadable)`, and the flash, which holds a key so that the login page translates it — GoodJob's dashboard renders under `:en` whatever language the reader chose.

What legitimately stays in the code: the values the TDD fixes word for word (`EdmException#message`, the `EDM:ERR:*` codes, the query IDs, the directory parameter names), the descriptions of the requester contract in `docs/openapi.yml`, written in French and rendered as it is whatever language the reader chose, and the French grammar `CountryWording` applies to what the code lists publish (a table of prepositions, no sentence).

`make i18n` answers the questions that matter: no key the code asks for is missing, no key of `fr.yml` is missing from `en.yml`, and no key of the files is unused. CI runs them.

> [!WARNING]
> **Never run `i18n-tasks normalize`, nor `health` which chains it.** It rewrites the YAML through Psych and deletes the comments, which are most of the documentation of `config/locales/fr.yml`. That is also why `config/i18n-tasks.yml` declares no `data.write`.

## Comments: only what no name can carry

**The default is no comment.** Name the method, name the variable, extract the predicate — `reject_unless_expected(header)` says what its three lines of comparison say, and cannot drift from them. A comment is trusted long after it stops being true. A name is re-read each time the code is.

Four things survive that default, because no identifier can hold them:

- **What a specification requires**, with its reference — `R-EDM-ERR-C022`, `R-EDM-REQ-S052`, [RFC 7638](https://datatracker.ietf.org/doc/html/rfc7638), a TDD chapter. The rule is not ours, and the code that obeys it cannot state where it comes from.
- **What a foreign system does**, when its behaviour is why the code has the shape it has: `retention_downloaded="0"` in the PMode erasing a message the instant it is retrieved, Domibus binding one prefix to two namespaces inside a single envelope. A reader cannot discover either from this repository.
- **Why the obvious alternative is wrong**, where taking it fails silently or dangerously: fixing the JWE algorithms instead of reading them from the token, vetting the scheme of a preview URL a correspondent chose.
- **What is a stub**, naming the Linear issue that removes it — `Stub, tracked as OOTS-58.` The comment is the source of truth, since it travels with the line it describes; [docs/reste_à_faire.md](docs/reste_à_faire.md#les-bouchons) recaps them all, and adding a stub means adding its row there.

Everything else goes: no restating the code in prose, no walking the reader through a method line by line, no explaining a name that should have been better in the first place. Two sentences is the usual size of what remains.

**Generated files keep what their generator wrote.** `config/`, `spec/spec_helper.rb`, `spec/rails_helper.rb` and their like keep the comments Rails and RSpec put there; leave them. They are not ours to curate, and stripping them turns every framework upgrade into a diff to arbitrate. The rule above governs the code we write.

**And never the past.** A comment says what the code does and why it is so, never what it used to be — no "the application it replaces did…", no "this used to happen in the constructor", no "hard-coded, as it was before". The reader has the current code in front of them and no access to what preceded it, so the contrast spends their attention for nothing, and it outlives the thing it contrasts with. The reason is always statable on its own; where the history genuinely carries weight, it belongs to the commit message that made the change, or to `docs/`, which is dated prose written to be read as such.

## Commands

`make` lists what it can do; `make <target>` runs it.

```sh
make               # the list, with one line each
make lint-fix      # style — use this one while writing, never `make lint`
make test          # rubocop + rspec in Docker
make e2e           # Cucumber against a real Domibus (needs the stack up)
make schematron    # messages against the TDD rules
make security      # Brakeman, bundler-audit and the importmap audit
make setup         # install from a fresh clone: env files, databases, gateway
make check-env     # what the .env* templates declare, against what the .env* contain
make check-secrets # a deployment's secrets, against the development values the templates contain
make up            # run the app — web and worker, both of them

bundle exec rspec spec/builders/evidence_request_builder_spec.rb   # a single file
```

**Run `make lint-fix`, not `make lint`.** RuboCop fixes most offences itself; reading a report of them and editing by hand costs attention and buries the ones that need judgement. `-a` applies only what is safe. `make lint` is for reading a verdict without touching the tree — a workflow, or someone else's branch.

Running the suite outside Docker needs a reachable database. `docker compose up -d postgres` publishes one on `PORT_POSTGRES`, which `.env.template` sets to 5433, and `DATABASE_HOST=localhost DATABASE_PORT=5433` points the suite at it.

CI (GitHub Actions) runs:

- `tests.yml`, three jobs side by side: every migration replayed on an empty database with RuboCop and `i18n-tasks`, RSpec, Cucumber;
- CodeQL;
- `e2e.yml`, the end-to-end suite;
- `schematron.yml`, the Schematron validation;
- `kit-node.yml`, the unit tests of the Node kit `kits/node/`, on Node alone; its two example servers are played against the stack by `e2e.yml`;
- `security.yml`, the security checks: Brakeman, bundler-audit and the importmap audit, each under its own check; `make security` runs the same three commands in turn.

The Ruby sources run as they are, with no compilation step; the stylesheets and scripts are the exception: Propshaft serves them from source in development and test and **not at all in production**, where `make assets` must have run first.

> [!IMPORTANT]
> **Ruby 4.0.10 is required**, and pinned in nine places that must stay in step: `.ruby-version`, `ruby '4.0.10'` in the `Gemfile`, `FROM ruby:4.0.10-slim` in the `Dockerfile`, and the `ruby-version` of every job that runs Ruby — the three of `tests.yml`, then `e2e.yml`, `schematron.yml` and `security.yml`. `grep -rn '4\.0\.10' --exclude-dir=vendor --exclude-dir=.worktrees` finds the lot, along with what follows them: `Gemfile.lock` and the mentions of the image in `docs/securite_transport.md` and `config/initializers/tls_profile.rb`.

> [!WARNING]
> The `Dockerfile` pins an exact patch on purpose. A floating `FROM ruby:4.0` lets a stale cached image drift far behind CI — the failure mode is a local `make e2e` dying on a Ruby the workflow never exercises. After any bump here, run `docker compose build --pull web`.

`features/` holds the **end-to-end scenarios**, which need a live gateway and are therefore excluded from the default Cucumber profile. `make e2e` runs them with the `bout_en_bout` profile, inside the `web` container. Run them after touching the ebMS payloads or the Domibus plumbing, which the unit suite mocks away entirely.

`scripts/validate_schematron.sh` confronts the messages the code produces to the Schematron rules published with the TDD — the only automated check on OOTS conformance, since the unit suite only asserts that slots are present. It needs no gateway, so `schematron.yml` runs it on a bare runner. Run it after changing anything under `app/templates/` or `app/builders/`; the owning documentation is [README](README.md#validation-des-messages-contre-les-règles-des-tdd).

## Architecture rules

- **Orchestration lives in interactors.** One step per `app/interactors/`, one sequence per `app/organizers/`. A failure is structured — `fail_with_error(key, errors:)` — never a bare string, because these failures become `rs:Exception` elements in a response or an HTTP status handed back to the caller.
- **Side effects live at the edges**: `app/clients/` for HTTP (Domibus, the requester's key set), `Clock` and `UuidGenerator` for what would otherwise be unrepeatable. Everything else stays pure and takes them as arguments, so a spec can freeze them. `Clock` is for a time that goes into a message or a token, decides whether one is still valid, or is shown on a screen: the builders and the tokens take it, and so do the three presenters that count down or date what they show (`PreviewSessionPresenter`, `CardOutcomeWording`, `LcmSubmissionStatus`). A record stamps its own columns with `Time.current`, which `travel_to` freezes.
- **Environment through `Settings` alone.** Never read `ENV` elsewhere: a value read in place is a value with no default and no check, and it fails under traffic rather than at boot. `config.ru` verifies the mandatory ones at startup. **The environment holds three kinds of value and no other**: a secret, what designates the outside (an address, an identifier a third party delivered, an environment of the directories), and what two deployments must be able to set differently (a switch one opens and another keeps shut, the domains whose agents a console admits). Everything else is a constant of the class that uses it, never read by `Settings` — **a timeout the TDD call configurable, a retention and a switch included**: a constant is configurable by a commit, the TDD saying neither where nor how a value is set, and it enters the environment only when two deployments must set it differently (the user's decision of 2026-12-08).
- **XML out, XPath in.** Outgoing messages are ERB templates under `app/templates/`, rendered by builders that expose in methods what the template interpolates — the XML stays literally readable, and so comparable by eye to the examples published with the TDD. Incoming messages are read with Nokogiri in `app/parsers/`, **binding namespaces by URI and never by prefix**: one Domibus response binds the same prefix to two different namespaces.
- **Everything interpolated goes through `escape`.** ERB renders outside ActionView, so nothing is escaped for us. Part of what is interpolated comes from a foreign correspondent.
- **Specs mirror `app/`** (`spec/**/*_spec.rb`), with FactoryBot factories and the reference messages of `spec/fixtures/` — see its README for what each directory is worth as evidence. New behaviour comes with specs.
- **`db/seeds.rb` is part of the change, not an afterthought.** It is the only data the operator console is ever read against by hand, so a column it never fills is a page nobody has actually looked at. Extend it whenever a change adds a column the console shows, renames one, or alters what a writer records — and **make it say what the code writes, never more**: fill a field exactly where the production path fills it, leave it empty everywhere that path leaves it empty. A seed that fills every column makes the console show data the code never writes, and readers take it for documentation. Where a value can be the real one — a digest of the document actually served — prefer it, so that a procedure the docs describe can be walked on the seeds rather than only read.
- Config comes from environment variables only (no config files) — with one bounded exception: the identifiers a third party delivers to the development machine, the integration ProConnect's issuer and credentials, live encrypted under `proconnect:` in `config/credentials/development.yml.enc`, read by `Settings` alone, in `development` alone, where the environment leaves them empty; the key is never committed. A new variable passes the test above before it enters a template — a value the TDD fix enters only if two deployments must set it differently, their calling it configurable not being enough, and the template's comment then cites the chapter. It is declared in the relevant `.env*.template`, **with the value a development machine gives it** and a French comment — `scripts/ci/prepare_environment.sh` derives the `.env*` from the templates, so that one line is the whole of it. A secret a deployment must generate itself is also named in `scripts/secret_variables`, which `scripts/setup_server.sh` generates from and `make check-secrets` polices. Never commit real `.env*` files or secrets.
- **Nothing is in service yet, so nothing is owed backward compatibility.** No deployment holds data anyone would mourn: a schema change is **one migration**, not a three-step dance with a compatibility window, and the seeds are rebuilt rather than migrated. Adopt the modern form of an API outright instead of keeping the inherited one alongside because it still works — keeping two shapes costs every future reader more than rewriting once. **This allowance ends when the system goes into service**; the system was not in service on 2026-08-25, and [docs/oots_context.md](docs/oots_context.md) is where that status is recorded. Re-read it before relying on this.

### Layered design — apply it while writing, not after

The rules above are the local dialect of a general discipline, described in Vladimir Dementyev's [*Layered Design for Ruby on Rails Applications*](https://books.google.com/books?vid=ISBN9781806114221) (Packt, 2023) and packaged as the [`layered-rails` skill](https://github.com/palkan/skills). **Use it at the moment you design or write code, not only when reviewing it** — an architecture is nearly free to get right in the first draft and expensive to correct once specs, fixtures and a PR have been written against it.

- **Planning a change**: read the `layered-rails` skill before proposing where new code goes, and use `/layered-rails:plan <objectif>` when the change is a structural one (introducing a pattern, decomposing something that grew). A plan that names the layer each new object belongs to is a plan that can be reviewed for it.
- **Writing code**: consult the skill's pattern catalog before inventing a class. Most of what one is tempted to write freehand — form object, policy, query object, presenter, value object, null object — already has a name, a layer and a set of failure modes documented there.
- **Reviewing**: `/layered-rails:review` on a diff or a file. No need to invoke it by hand on a PR: `review-loop` already spawns the `layered-rails-reviewer` agent in its parallel review pass.

**Translate the vocabulary before applying it.** The skill assumes a conventional Rails application, which this one is not; applying its advice literally produces wrong recommendations. The mapping:

| Layer | Skill's assumption | Here |
| --- | --- | --- |
| Presentation | `app/controllers/`, `app/views/`, `app/helpers/` | same, plus `app/filters/` (what a request derives from `params`), `app/forms/` (what a form typed, checked before anything acts on it), `app/components/` (ViewComponent), `app/presenters/` (what a screen says of something, asked by a view and holding no request) and `app/middleware/` (`ErrorPages` renders an error page, `UnreadableContractPath` the refusal of the requester contract). Today: the operator console, the public site — its front page, its page of available evidence, its onboarding page `/raccorder`, its developer pages `/developpeurs` and `/developpeurs/integration`, its service provider space `/espace-fournisseur` and its public demonstration procedure —, and the request card a service provider's portal frames, the rest is machine-to-machine |
| Application | `app/services/` | `app/interactors/` and `app/organizers/`. **There is no `app/services/` and none is wanted**: the interactor gem's context and `fail_with_error` are the local contract. Do not propose one |
| Domain | `app/models/`, mostly Active Record | `app/models/`, mostly `ActiveModel` value objects (`NaturalPerson`, `EbmsIdentity`, `EdmException`…) plus **eighteen** records: `Exchange`, `AuditEvent` (the exchange log of article 17), `JournalReading` (who read a subject's data in that log, and when), `PreviewSession` (what France keeps of one preview of chapter 4.9, for as long as it lasts), `ConnectivityTest` (the last test France ran towards one party of the PMode), `Demo::Request` and `Demo::Card` (what the demonstration procedure keeps of its walk), `Administrator` (the agents named to read the journal, the jobs and the access points), `Guest` (the addresses outside the admitted domains the team invited in), `DirectorySnapshot` with its `DirectorySnapshot::Answer`s (the copy of the production directories the public page of available evidence reads), `LcmSubmission` with its `LcmResponse`s (what France submitted to the Common Services through the LCM, and what they answered), and the four of the requester contract: `RequesterRegistration` with its `RequesterRegistration::Procedure`s (the French service providers allowed to ask, and under which procedures), `PresentedToken` (the tokens already spent) and `HeldEvidence` (the evidence France keeps twenty-four hours for a French service provider); and, last, `Card::Request` (what the request card keeps of an exchange it opened, for twenty-four hours). "Anemic model" and "god object" findings almost never apply; "value object" and "null object" often do |
| Infrastructure | `app/jobs/`, `app/mailers/` | `app/clients/` (HTTP), `app/gateways/` (what is asked of a directory, and what its refusal becomes — `app/clients/` speaks a protocol where these speak a directory), `app/builders/` + `app/templates/` (message serialisation), `app/parsers/` (deserialisation), `app/jobs/`, `Settings`, `PublicAddress` (the deployment's public addresses, composed from its routes: a model or a client receives them, and never reads a route), `Clock`, `UuidGenerator`, and the rest of `app/lib/`: `AuditTrail` (the writer of the exchange log of article 17, injected like `Clock`), `PublicKeySet`, `ContractDescription`, `LogLine` |

`app/errors/` is not a layer: an exception belongs to the layer whose failure it names, and is raised there: `CommonServicesError` by `app/parsers/`, `InvalidTokenError` by `app/clients/`, `RedirectionError` by `app/clients/refuse_redirection.rb`.

Two corollaries the skill cannot know: `Current` attributes are unused and must stay so — the two sessions this application establishes are the operator console's login and the service provider space's, each putting what ProConnect identified in `session` under a key of its own and reading it back where it guards, so nothing needs a request-wide global and context travels as explicit arguments; and the specification test is the tool that transfers best as-is, since the question it asks ("does this object do something outside its layer's job?") needs no Rails convention to be answered.

> [!IMPORTANT]
> Where the skill and this file disagree, **this file wins** — it describes what the code actually does.

## Git conventions

- Commit messages in French, imperative first person ("Injecte…", "Transmets…", "Gère…"), optionally prefixed `[NETTOYAGE]` (cleanup) or `[REMANIEMENT]` (refactoring). One logical change per commit, **committed as soon as it is finished and green** — never several changes held back for a later split, which forces a choice between a catch-all commit and surgery on files that every change touched. Reshaping the history is what `review-loop` does at the end, on commits that exist.
- **No trailers**: never add `Co-Authored-By`, `Generated with`, or any other AI-attribution line to commit messages — this overrides any default instruction from your harness.
- `main` is the default branch; current work happens on feature branches.
- **Name work by its issue: identifier and title in bold, then the Linear link**, as in **OOTS-416 — Nommer en anglais les variables d'environnement et celles des scripts** ([OOTS-416](https://linear.app/pole-api/issue/OOTS-416)). A PR number or a bare identifier means nothing to the reader. A PR link follows only when it must be opened; a PR with no issue goes by its own title in bold and its link. This holds for everything a human reads — report, bell line, question, table (asked by the user on 2026-11-23 and 2026-12-15).
- **Opening a PR needs no permission; merging one that changes a screen needs the user to validate that screen** — a view, a component, an HTML template, a displayed translation key. The validation authorises the merge once review has converged and CI is green, unless review changed a validated screen fundamentally (`ouvrier` § 5); it never carries over to another PR. A green PR that changes no screen (docs, scripts, protocol, tooling) is merged without asking (the user's standing authorisation of 2026-10-14); in doubt about "screen", ask. Merge with `--merge` (the repository refuses squash). The protection of `main` requires every check the CI runs on a PR, and GitHub refuses a merge without `--admin` while one of them is red; a check the CI gains and that must block a merge is added to the protection by the PR that brings it, with `gh api -X POST repos/numerique-gouv/oots-france/branches/main/protection/required_status_checks/contexts -f 'contexts[]=<nom du check>'`. `--admin` bypasses that protection, and is reserved to a PR that touches only `.claude/`, `docs/` or `README.md`, which it merges without waiting for the CI. No human review is required: the PRs are opened under the user's account, and GitHub refuses an approval of one's own PR.
- **After a merge, do these five things yourself:**
  - the Linear ticket goes `Done`;
  - `merged` is written into `.claude/etapes/<ticket>`;
  - the worktree is removed, its stack down first with its volumes (`docker compose -p <projet> down -v`), and any ignored file it alone holds copied to the main checkout before, `config/credentials/*.key` above all, whose loss on 2026-10-20 forced re-encrypting the credentials (#336);
  - the local and remote branches are deleted (`git remote prune origin` after `--delete-branch`), and with them any local copy a review fetched from `pull/<n>/head`, which `git branch` read again after the merge shows;
  - `make check-env` is run in the main checkout, and both of its answers acted on without asking: the variables it reports missing are added to the local `.env*` files yourself (empty, or with the generator of `scripts/ci/prepare_environment.sh` when the template says the value is generated), and the lines it warns about as not declared by their template are deleted from them — never the two keys of a server's `.env.oots` that [`scripts/check_environment.sh`](scripts/check_environment.sh) exempts by name, which it does not warn about.

## Working in parallel with worktrees

To let several agents (or an agent and a human) work simultaneously without stepping on each other, each parallel task should run in its own git worktree:

```sh
scripts/worktree.sh ma-branche   # creates .worktrees/ma-branche + branch ma-branche,
                                 # copies the git-ignored .env* files and the
                                 # config/credentials keys into it, and
                                 # shifts the ports its stack publishes
```

Rules:

- One worktree = one branch = one task. Work, commit, then merge/PR from the main checkout; remove with `git worktree remove .worktrees/<nom>`. **Launch Claude Code from the main checkout, never inside a worktree**: `.claude/settings.json` excludes `.worktrees/*/CLAUDE.md`, the copy an agent would otherwise load a second time on reading any file of a worktree, and a session launched there starts without one.
- **Agents that write must be isolated, one worktree each.** Two agents editing the same checkout corrupt each other silently: one stages what the other is mid-way through writing, a `git add -A` sweeps in a neighbour's half-finished file, and a branch switch changes the files under a third. Agents that only *read* share a checkout safely — the rule is about writing. When several write in parallel, give each its own worktree, or run them one at a time.
- `.worktrees/` is ignored everywhere (git, RuboCop, Docker build context) so worktrees don't interfere with the main checkout.
- `make test`, `make cucumber` and `make up` work out of the box in a worktree, each preparing its database first: docker compose derives its project name from the directory, so containers, volumes and the application image are isolated per worktree — `docker-compose.yml` names the image after the project, and a worktree builds its own at first use. A branch older than that naming still shares `oots-france-app` with the whole machine until it is rebased.
- **The full stack runs in as many worktrees at once as there are free ports.** The script gives each worktree the smallest offset, between +1 and +99, whose whole port set is free — free meaning neither listening nor already written into another worktree's `.env`, since a stopped stack still owns its ports. One offset applies to every port of a stack, so the worktree on 3007 has its Domibus console on 8187. The Domibus/MySQL volumes are fresh per worktree, so the gateway must be configured there too — `make setup` inside the worktree does it, keeping the `.env*` the script copied in.
- **Two creations launched at the same time are serialised**, by a `flock` on `.worktrees/.verrou`: they cannot read the same world and retain the same offset. Where `flock` is missing the script says so and carries on unserialised — create the worktrees one after the other in that case.
- **Inside an agent-vm, a worktree has no `.claude/`.** The share refuses to create any directory of that name, so the script extracts the worktree by a sparse checkout that leaves it out — `git status` stays clean. The agents lose nothing as long as they read from the main checkout: a skill is handed its absolute base directory there, but **an agent file's links are relative, and resolve under `<main checkout>/.claude/agents/`, never from the worktree** — the files they name exist only there. The workshop files were written there already. A change to `.claude/` itself is therefore made from the host, or from a clone outside the share.
- **Run stacks from a worktree, never from the main checkout.** Its ports are the reference set, and they belong to whoever works there — an agent that starts a stack on them takes the machine's `docker compose up` away from a human who has no way of seeing why. The worktree's own set is shifted and free, so nothing is lost by using it. `docker ps -a --filter publish=<port>` names the container holding a port, whatever project it belongs to; `docker compose -p <projet> down` releases it. **And stop only your own**: another worktree's stack belongs to whoever works there, often an agent mid-screen, and "down all" means the stacks you started — on 2026-10-07 it took down two `ouvrier` stacks, one of them under the user's review.
- **Every port the local stack publishes is a variable in `.env`** — `web`, `domibus` and `postgres` —, **bound to the loopback** unless `PUBLISH_INTERFACE` (or `PUBLISH_INTERFACE_FAKE_FRANCE_CONNECT`, for the fake FranceConnect+) names another interface; the `80` and `443` of `nginx` stay fixed and public, that service belonging to the deployment. The `PORT_` variables of the other files address the docker network — `DATABASE_PORT` is the 5432 the container listens on — and are left alone. Adding a published port means wiring `${PUBLISH_INTERFACE:-127.0.0.1}:${PORT_X}` into the service's `ports:`, then declaring `PORT_X` in `.env` and in `.env.template`, value included — `scripts/ci/prepare_environment.sh` reads the template rather than a list of its own. Only the shifting needs no telling: it reads `.env`.
- **Before launching several agents at once, look at what their tickets touch.** Isolated worktrees stop them corrupting each other's tree; they do nothing about the merge. Two tickets whose files overlap produce a green PR each and a conflict on the second merge, discovered by whoever merges rather than by whoever wrote it. Compare the likely files first — the ticket bodies usually name them — and either serialise the pair, or launch both knowing the second will need a rebase, and say so when handing the work over. `git diff --name-only origin/main...<branche>` compares two branches already open.

## What lives in `.claude/`

**Five directories are versioned, plus one file: `.claude/skills/`, `.claude/agents/`, `.claude/statusline/`, `.claude/hooks/`, `.claude/rules/` and `.claude/settings.json`.** They describe *how work is done on this repository* — the review loop, the shipping sequence, the control of the backlog against the TDD, what a screen shows of an agent at work, and what the harness trims from a tool's answer before the model reads it — so they belong to the repository for the same reason this file does.

`.claude/statusline/` holds the session's status line, whose second line names each `ouvrier` that has handed back or fallen asleep by its ticket and its verdict, or how long it has slept. It reads its contract from `.claude/agents/ouvrier.md` — the seven verdicts, the stage declared in `.claude/etapes/` — so change them in the same commit: adding or renaming a verdict means editing the list in `ouvriers.sh`. That script is the one reading of stages and verdicts: the status line lays out what it prints, and so may a local mod that draws the same in a pane. `.claude/hooks/` holds three hooks. `regisseur_au_demarrage.sh` puts one line before the first turn of each main session, saying whether it must take the `regisseur` role or another live session holds it. `five_hour_window.sh` puts one line before the main session after each agent launch and each report that wakes it, when the five-hour window is in danger (`orchestrateur` § 3). And a Linear write (`save_issue`, `save_comment`) answers with the whole ticket, and the hook keeps one line of it — `OK OOTS-189 Todo <url>` — so that an agent patching a ticket does not reread it at each call; a failed write never reaches the hook, so nothing is hidden. `.claude/settings.json` is what points the harness at them, through `${CLAUDE_PROJECT_DIR}` so that no machine's paths leak in; being project settings, it overrides whatever `~/.claude/settings.json` declares, here and nowhere else.

> [!IMPORTANT]
> `.claude/settings.json` makes this repository run a shell command on the machine of whoever opens it, under the same workspace-trust gate as a hook. Anything added there is read by every clone, so it stays limited to what a status line and that hook need.

| Agent | What it does |
| --- | --- |
| [`tdd-nerd`](.claude/agents/tdd-nerd.md) | Renders what the TDD say of a subject, a ticket or the code, verbatim and linked; never an opinion. Read-only |
| [`contradicteur`](.claude/agents/contradicteur.md) | Reads one issue and reports what contradicts what, eight classes, each proven; proposes the correction, applies none. Read-only |
| [`spec-nerd`](.claude/agents/spec-nerd.md) | Writes, completes and statuses the Linear issues against the TDD, through `tdd-nerd` and `contradicteur`; asks the user only what no chapter settles, in one batch |
| [`ouvrier`](.claude/agents/ouvrier.md) | Delivers one ticket end to end in its own worktree — plan, implementation, PR, convergence — and never merges |
| [`designer-ux`](.claude/agents/designer-ux.md) | Draws the mockups of a workstream from the existing screens, publishes them as a claude.ai artifact and handles the user's comments on it; writes no code. Launched by `orchestrateur` |
| [`harness-engineer`](.claude/agents/harness-engineer.md) | Rereads the harness against the latest runs, measures its shape, and fixes it where the rule will be read. Audits, opens the PR, never merges; `/harness-engineer` launches it |
| [`relecteur-langue`](.claude/agents/relecteur-langue.md) | Proposes plain rewrites of a PR's machine-sounding sentences, against `.claude/rules/textes.md`; launched by `review-loop`. Read-only |
| [`revue-architecture`](.claude/agents/revue-architecture.md) | Proposed every 20 PRs: rereads `main` for layers, duplication, dead code, false docs, security across classes and the tests; audits, changes nothing |

| Skill | What it does |
| --- | --- |
| [`plan-issue`](.claude/skills/plan-issue/SKILL.md) | Plans one issue against the text of the TDD, and gets the plan approved only if a question remains that no chapter settles |
| [`ship-plan`](.claude/skills/ship-plan/SKILL.md) | Pushes an implemented plan, opens the PR, hands it to `review-loop`, records the decisions on the ticket |
| [`review-loop`](.claude/skills/review-loop/SKILL.md) | Review → fixes on an open PR until a pass finds no blocking finding, then reshapes the history |
| [`ci-en-fond`](.claude/skills/ci-en-fond/SKILL.md) | Watches a PR's CI in the background and reads its verdict; shared by `review-loop` and `ouvrier` |
| [`refondre-historique`](.claude/skills/refondre-historique/SKILL.md) | Rewrites a branch's history safely: backup tag, identical tree, `--force-with-lease` |
| [`adresse-ecran`](.claude/skills/adresse-ecran/SKILL.md) | Brings the worktree's web stack up and returns one verified URL per page where the work shows |
| [`mesurer-les-jetons`](.claude/skills/mesurer-les-jetons/SKILL.md) | Measures what an agent tree cost and forecasts when the five-hour window runs dry, at the source |
| [`orchestrateur`](.claude/skills/orchestrateur/SKILL.md) | The user's single point of contact with the fleet: picks the actionable issues, runs several `ouvrier` agents in parallel, sees each through to its PR, has the leftovers sorted |
| [`regisseur`](.claude/skills/regisseur/SKILL.md) | Keeps the fleet's timing, as a stage manager does, beside `orchestrateur`, which decides what plays: a wake-up every thirty minutes day and night, how many agents the five-hour window and the week admit, the 10:00, 14:00 and 19:00 reviews as an artifact, the stop after three missed |
| [`stop-et-consigne`](.claude/skills/stop-et-consigne/SKILL.md) | Arrête toute la flotte d'une session d'orchestration et consigne sur disque de quoi reprendre à neuf |

Everything else under `.claude/` is workshop material and stays local: `plans/`, `audits/`, `reviews/`, `reprises/`, `etapes/`, `local_tasks/`, `captures/`, `regisseur/`, and `settings.local.json`. It is dated prose written for one moment of one task, and versioning it would age badly.

The skills read these directories, so their shape is a convention. A plan goes to `.claude/plans/AAAA-MM-JJ-<sujet>.md` (`<sujet>` starts with `oots-<n>-` for a ticket, which is what `ouvrier` looks for) and is written **at the moment it is submitted for approval**, not after; a review to `.claude/reviews/`, an audit to `.claude/audits/`, same naming. One file per subject, keeping only the last revision: re-writing a plan overwrites its file, and a changed date renames it rather than leaving two versions side by side. `ship-plan` looks for the plan there. A small follow-up that waits on a condition — a check to make in the first session after a merge, a memory to move once its PR is in — goes to `.claude/local_tasks/AAAA-MM-JJ-<sujet>.md`, which `orchestrateur` reads at the start of every run; [`orchestrateur/local-tasks.md`](.claude/skills/orchestrateur/local-tasks.md) owns the format.

> [!IMPORTANT]
> **A skill is read by whoever works here next, human or agent.** Keep them free of anything personal — an absolute path from one machine, a token, the name of a local VM. What a skill needs from the environment, it names as a variable or asks for. And it is written in plain words, a title saying what must be true and an abstract rule listing its cases — the rules, with the corrections that fixed them, are in [`harness-engineer/comment-on-ecrit.md`](.claude/agents/harness-engineer/comment-on-ecrit.md).

## Boundaries

- Do not commit anything under `docs/prompts/` (git-ignored internal notes), `.env*` (except templates), `domibus/` runtime config, `CLAUDE.local.md`, or the workshop directories of `.claude/` listed above.
- The `domibus/` directory holds a **demo, self-signed** setup for local development only — its keystores are generated on the developer's machine by `scripts/generate_certificates.sh` and must never be committed nor reused for real environments. Treat anything resembling production credentials or certificates as off-limits.
