Rails.application.routes.draw do
  root 'home#index'

  # The probe continuous integration polls, once it has started the compose
  # stack, to learn when the application answers.
  get '/up', to: 'rails/health#show', as: :rails_health_check

  get '/auth/public_keys', to: 'auth#public_keys'

  # The public page of available evidence, read from a copy of the production
  # directories.
  post 'justificatifs_disponibles/mise_a_jour', to: 'available_evidence/refreshes#create',
    as: :available_evidence_refresh
  get 'justificatifs_disponibles', to: 'available_evidence#index', as: :available_evidence_index
  get 'justificatifs_disponibles/:requirement_id', to: 'available_evidence#show', as: :available_evidence

  # The public page a French service provider reads before connecting a procedure.
  get 'raccorder', to: 'onboarding#show', as: :onboarding

  # The two public pages its developer reads: a quick start, and the guide to
  # integrating the card and the requester contract.
  get 'developpeurs', to: 'developers#show', as: :developers
  get 'developpeurs/integration', to: 'developers/integrations#show', as: :developers_integration

  # The service provider's space, which shows and amends the registration of
  # the SIRET ProConnect returns for the agent and no other — no route names a
  # registration. Its two ProConnect returns are its own, so that each
  # controller knows one session only.
  scope 'espace-fournisseur', module: :provider_space, as: :provider_space do
    get '/', to: 'connections#show', as: :root
    get 'modifier', to: 'connections#edit', as: :edit
    patch '/', to: 'connections#update'
    resource :session, only: %i[create destroy]
    get 'proconnect/retour_connexion', to: 'pro_connect#login_callback', as: :pro_connect_login_callback
    get 'proconnect/retour_deconnexion', to: 'pro_connect#logout_callback', as: :pro_connect_logout_callback
    # As the console's: the button drawn in development and test, the link in
    # development alone.
    post 'session/developpement', to: 'development_sessions#create', as: :development_session if Rails.env.local?
    get 'session/developpement', to: 'development_sessions#show' if Rails.env.development?
  end

  # The addresses of the demonstration procedure, outside `/admin` and so
  # outside what `AdminAuthentication` closes. `docs/eidas_context.md` says why
  # the three FranceConnect+ ones answer publicly.
  #
  # The fourth is what makes the procedure a requester like any other: OOTS-France
  # reads a requester's signing keys at the address its registration declares,
  # which `Demo::Registrations` writes under `/demo`.
  scope :demo, as: :demo do
    get 'auth/public_keys', to: 'demo/auth#public_keys'
    get 'franceconnect/cles_publiques', to: 'france_connect#public_keys', as: :franceconnect_public_keys
    get 'franceconnect/retour_connexion', to: 'france_connect#login_callback', as: :franceconnect_login_callback
    get 'franceconnect/retour_deconnexion', to: 'france_connect#logout_callback', as: :franceconnect_logout_callback

    # Where the evidence is delivered to the procedure, at the address its
    # registration declares; `EvidenceForwarder` carries on it
    # the two identifiers chapter 4.4 §4.3.2 defines. It is therefore the
    # address of a service provider's server, and no more part of the console
    # than the four above.
    post 'oots/document', to: 'demo/evidence_deliveries#create'
  end

  # The requester contract a French service provider programs against,
  # described in docs/openapi.yml — every route of this scope but the one that
  # serves that description.
  scope 'api/v1', as: :api do
    get 'openapi.json', to: 'api_descriptions#show', as: :description, format: false

    post 'evidence_requests', to: 'evidence_requests#create', as: :evidence_requests

    # The exchange settles afterwards, on another connection: the procedure
    # reads back here the state of the exchange whose identifier it was given.
    get 'evidence_requests/:exchange_id', to: 'evidence_requests#show', as: :evidence_request

    # The evidence France holds twenty-four hours for a procedure, withdrawn by
    # its server and opened by the user's request card.
    get 'evidence_requests/:exchange_id/document', to: 'held_evidences#show', as: :held_evidence, format: false

    # Chapter 4.9: the procedure confirms the preview a correspondent asked for,
    # and France emits the second request.
    post 'evidence_requests/:exchange_id/preview', to: 'preview_confirmations#create', as: :preview_confirmation

    # What the directories publish for a procedure in a country, read before
    # any request: it asks the directories alone, and opens nothing.
    get 'resolution', to: 'resolutions#show', as: :resolution
  end

  # The same description, rendered by Swagger UI.
  get 'api/docs', to: 'api_documentation#show', as: :api_documentation

  # The request card a service provider frames in its portal's page, client of
  # the contract above and of nothing else (OOTS-351, decision D1): its page, and what
  # its lists, its button and its waiting ask, each answering a fragment.
  scope 'card/v1', module: :card do
    get '/', to: 'cards#show', as: :card
    post 'resume', to: 'cards#resume', as: :card_resume
    patch 'country', to: 'countries#update', as: :card_country
    patch 'evidence_type_list', to: 'evidence_type_lists#update', as: :card_evidence_type_list
    patch 'provider_classification', to: 'provider_classifications#update', as: :card_provider_classification
    post 'request', to: 'requests#create', as: :card_request
    post 'state', to: 'states#create', as: :card_state
    post 'preview_confirmation', to: 'preview_confirmations#create', as: :card_preview_confirmation
  end

  # The loader that frames the card and its stylesheet, one address per
  # version, each never changing (OOTS-351 RG3).
  get 'card/:version/loader.:extension', to: Card::LoaderEndpoint, as: :card_loader, format: false,
    constraints: { version: Regexp.union(Card::LoaderEndpoint::VERSIONS),
                   extension: Regexp.union(Card::LoaderEndpoint::TYPES.keys) }

  # A fake procedure portal placing the card from another origin, where the
  # card is looked at: on a development machine and in the suites, and
  # nowhere else, as the development session of the console.
  if Rails.env.local?
    get 'fake_portal', to: 'fake_portal#show', as: :fake_portal
    post 'fake_portal/token', to: 'fake_portal/tokens#create', as: :fake_portal_token
    post 'fake_portal/document', to: 'fake_portal/documents#create', as: :fake_portal_document
  end

  # Where a correspondent's preview space sends the user back (chapter 4.9 §5):
  # a relay that renders nothing and redirects to the procedure.
  get 'retour/:token', to: 'returns#show', as: :preview_return

  # France's preview space (chapter 4.9), the one page an end user reaches,
  # under the segment of the line of the request it settles. Any segment is
  # routed, dot included: one France did not issue gets the page saying the
  # link is no longer valid, not a routing error.
  scope 'previsualisation/:version', constraints: { version: %r{[^/]+} } do
    get ':token', to: 'preview_sessions#show', as: :preview_session
    get ':token/document', to: 'preview_sessions#document', as: :preview_session_document
    get ':token/retour', to: 'preview_sessions#return_link', as: :preview_session_return
    post ':token/choix', to: 'preview_sessions#decide', as: :preview_session_choice
  end

  # Where FranceConnect+ brings back the user the preview space sent to
  # identify again (chapter 4.9 §2, steps 15-17). One address, outside every
  # segment, for it is declared to FranceConnect+ once and for all, and each
  # declared path costs a round of its form.
  get 'previsualisation_franceconnect/retour_connexion', to: 'preview_identifications#login_callback',
    as: :preview_franceconnect_login_callback

  # Domibus is the caller, and it calls from the network: the route is
  # authenticated.
  post '/domibus/notifications', to: 'domibus_notifications#create'

  # Every page of an example procedure, drawn once per portal.
  concern :example_portal do
    root to: 'home#show'
    resource :identification, only: %i[create destroy]
    resource :application, only: %i[show create], path: 'formulaire'
    get 'dossier-depose', to: 'applications#submitted', as: :submitted_application
    get 'dossier-depose/diplome/:exchange', to: 'diplomas#show', as: :retrieved_diploma,
      constraints: { exchange: /[\w-]+/ }, format: false
    # Read by the loader alone, and so in English.
    post 'card/token', to: 'tokens#create', as: :card_token
  end

  # Every page of the demonstration procedure, drawn twice: under the console,
  # for every admitted agent, and on the public site, for anyone.
  # `Demo::Entrance` says what tells the two apart.
  concern :demo_walk do
    # The screen the user picks the line of the walk on, and the one
    # address of the walk no line names.
    root to: 'versions#index'

    # Every page of the walk under the line it plays: `v2.0` or `v1.2`, the
    # identifier `R-DSD-RESP-C015` writes less its prefix. Constrained, and so
    # read whole despite its dot, which Rails would otherwise take for a format;
    # any other segment is an address that does not exist.
    scope ':version', constraints: { version: EdmSpecification::SEGMENTS } do
      # The screen the procedure the walk plays is chosen on.
      get '/', to: 'procedures#index', as: :procedures

      # Every page of the walk under the procedure it plays, its code right
      # after the line: what a request may name in `Procedure` and nothing
      # else, `R-EDM-REQ-C003` being FATAL.
      scope ':procedure', constraints: { procedure: Regexp.union(ProcedureCode::ADMITTED) } do
        get '/', to: 'home#show', as: :home
        # `create` and not `show`: starting the European flow writes the `state`
        # and the `nonce` its return is checked against, which a prefetched or
        # replayed GET would overwrite. `destroy` and not a GET for the same
        # reason: ending it writes the `state` of the sign-out.
        resource :identification, only: %i[create destroy]
        # Where the user comes back to, identified, and the only page an exchange
        # is asked for from: a request card per requirement, placed by the
        # loader as a service provider's portal places it (OOTS-395). The card
        # does everything else — the country, the combination, the answers, the
        # request, the preview, the state and the document — through the
        # contract alone.
        #
        # `resource` and not `resources`: there is one such page and no identifier
        # reaches it, the session saying which documents are this user's.
        resource :documents, only: :show, controller: 'documents'
        # A card the user adds to the documents page, beyond those the
        # Evidence Broker lists for the procedure, and takes off it again.
        resources :cards, only: %i[create destroy], path: 'cartes', param: :requirement
        # The token route the card of each requirement names: a beneficiary
        # token for `{}`, a call token for an exchange of this card. Read by the
        # loader alone, and so in English where the pages around it are French.
        post 'cards/:requirement/token', to: 'tokens#create', as: :card_token
      end
    end
  end

  # The same walk on the public site, where a visitor plays the user of the
  # procedure without any session of the console. Matched only where a
  # FranceConnect+ is declared, without which a visitor could not identify:
  # elsewhere the address answers 404, rather than existing and refusing.
  constraints(->(_request) { Demo::Entrance::PUBLIC.open? }) do
    namespace :demonstration do
      concerns :demo_walk

      # The example procedures, each a portal under a registration of its own:
      # that of a fictitious French authority (OOTS-408), where a graduate of
      # another member state asks for the recognition of their qualifications,
      # and a simulated Belgian one (OOTS-409), where a French graduate does.
      # Neither segment is a line of the walk, whose segments are constrained.
      scope 'diplome-etranger', module: :example, as: :example do
        concerns :example_portal
      end
      scope 'diplome-francais', module: :belgian_example, as: :belgian_example do
        concerns :example_portal
      end
    end
  end

  namespace :admin do
    root to: 'home#show'
    resource :session, only: %i[new create destroy]
    # Where an agent nobody named administrator is sent from the journal, the
    # jobs and the access points.
    get 'acces_reserve', to: 'restricted_access#show', as: :restricted_access

    # The two addresses the deployment declares to ProConnect, which answer
    # without a session: the agent comes back to them from ProConnect.
    get 'proconnect/retour_connexion', to: 'pro_connect#login_callback', as: :pro_connect_login_callback
    get 'proconnect/retour_deconnexion', to: 'pro_connect#logout_callback', as: :pro_connect_logout_callback

    # The way in without ProConnect, for a development machine and the suites,
    # which have no credentials to present. Drawn in those two environments
    # and nowhere else: in production the address does not exist, rather than
    # existing and refusing. Decided by `Rails.env`, never by a variable a
    # deployment could set.
    post 'session/developpement', to: 'development_sessions#create', as: :development_session if Rails.env.local?
    # The same way in, as a link that names the page it leads to (`?to=`), so
    # that an address handed out for review opens already signed in. In
    # development alone: no suite needs it.
    get 'session/developpement', to: 'development_sessions#show' if Rails.env.development?

    # The demonstration procedure: the front half of an Online Procedure Portal,
    # played by the operator. It is the one corner of the console that does not
    # observe an exchange — `docs/espace_administration.md` says why it is
    # nonetheless here.
    namespace :demo do
      concerns :demo_walk
    end

    # What France declares to the directories, read from what they publish and
    # never from the tables of the declaration.
    namespace :declaration do
      root to: 'home#show'
      resources :requirements, only: :index, path: 'exigences' do
        # A French evidence type added to a requirement or changed, addressed by
        # the last segment of each identifier, as everywhere in the console.
        resources :evidence_types, only: %i[new create edit update], path: 'justificatifs'
      end
      # A French procedure declaration added or changed, addressed by its
      # identifier, a UUID (`R-EB-SUB-C015`).
      resources :procedures, only: %i[index new create edit update], path: 'demarches'
      # Where the administrator waits for the answer to what was submitted.
      resources :submissions, only: :show, path: 'soumissions'
    end

    # The log is walked through its events, and only through them: the listing
    # is the one at the root, narrowed by whichever identifier one holds. An
    # exchange and a conversation have a page each, reached from an event —
    # they group these events, and neither is a listing one starts from.
    namespace :journal do
      root to: 'events#index'
      resource :subjects, only: %i[show create]
      resources :events, only: :show
      resources :exchanges, only: :show
      resources :conversations, only: :show do
        resource :test_files, only: :show
      end
    end

    # The pages carry short identifiers only — a procedure code, the last
    # segment of a Semantic Repository URL. The whole identifier names a
    # different host in acceptance and in production.
    namespace :common_services do
      root to: 'catalogue#show'
      # What a country draws from a procedure is a page of its own, and not a
      # filter: a procedure imposes the same requirements nowhere. It is reached
      # by two paths, which show the same thing and each of which keeps its own
      # breadcrumb — one descends from a procedure to a country, or the reverse,
      # and the path walked is not rewritten along the way.
      resources :procedures, only: %i[index show], param: :code do
        get 'countries/:country_code', to: 'procedures#country', as: :country
      end
      # A country is two questions, as a requester and as a provider: its own
      # page leads to the page of each.
      resources :countries, only: %i[index show], param: :code do
        get 'procedures', to: 'countries#procedures'
        get 'procedures/:procedure_code', to: 'countries#procedure', as: :procedure
        get 'requirements', to: 'countries#requirements'
      end
      resource :resolution, only: :show
      # The parties of the PMode the gateway has loaded, and the connectivity
      # tests France runs towards them — one party, or all of them at once.
      # Here, beside the directories, because it is the other thing France
      # reads of the network it belongs to; it asks the gateway, not the
      # Commission.
      resources :access_points, only: :index
      resources :connectivity_tests, only: :create
      resources :requirements, only: %i[index show] do
        get 'procedures', to: 'requirements#procedures'
        get 'countries/:country_code', to: 'requirements#country', as: :country
        get 'evidence_types/:id/providers', to: 'providers#index', as: :evidence_type_providers
      end
    end
  end

  mount GoodJob::Engine => '/admin/jobs', as: :admin_jobs
end
