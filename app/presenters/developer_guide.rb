# What the developer pages say of the deployment serving them: its address,
# the latest card loader it serves and the digests that pin it, the page a
# portal writes around the card, and the excerpts of the two example servers.
#
# The excerpts are copies of `kits/node/examples/*/server.js`, which the image
# leaves out: `spec/presenters/developer_guide_spec.rb` keeps them identical to
# the code the kit's CI runs.
class DeveloperGuide
  EXCERPTS = Rails.root.join('app/presenters/developer_guide')

  # By section, the names its excerpts use that none of them defines, imports
  # and Node globals aside: the example server defines them, the guide explains
  # each. The kit section leaves out those the server section explains.
  NAMES = {
    server: %w[OOTS SIRET TIMEOUT kid signingKey ootsKey UnreadableKeySet state app session deliveryLimit cases attach
               received digestOf],
    kit: %w[sessions],
  }.freeze

  KIT_DIRECTORY = "#{ApplicationHelper::REPOSITORY_ADDRESS}/tree/main/kits/node".freeze
  BARE_EXAMPLE = "#{ApplicationHelper::REPOSITORY_ADDRESS}/blob/main/kits/node/examples/without-the-kit/server.js".freeze
  # The kit is not on npm. npm only links a folder outside the project and leaves
  # its dependencies uninstalled; `--install-links` installs the kit with them.
  KIT_INSTALLATION = <<~SH.chomp.freeze
    git clone #{ApplicationHelper::REPOSITORY_ADDRESS}.git ../oots-france
    npm install --install-links ../oots-france/kits/node
  SH
  JOSE = 'https://github.com/panva/jose'.freeze
  PROCEDURES_LIST = 'https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/codelists/OOTS/Procedures-CodeList.gc'.freeze
  FRANCE_CONNECT_SANDBOX = 'https://docs.partenaires.franceconnect.gouv.fr/fs/devenir-fs/projet-bac-a-sable-fcplus/'.freeze

  TDD = 'https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages'.freeze
  CHAPTERS = { general: "#{TDD}/973932933", request: "#{TDD}/973932961", preview: "#{TDD}/973932935",
               matching: "#{TDD}/973932924" }.freeze

  # The refusals the guide names, among those the contract renders.
  REFUSALS = %i[invalid_token unknown_requester procedure_not_registered exemption_not_declared
                unknown_evidence_type evidence_erased requester_keys_unreachable common_services_refused].freeze

  # The values of `reason` beside an `unavailable`, in the order a portal meets
  # them (OOTS-499 RG1, RG6).
  REASONS = %w[
    no_procedure origin_not_registered page_outside_origin resolution_refused nothing_to_ask not_ready
    token_route_failed request_refused exchange_unreadable gave_up_waiting preview_unconfirmed
    preview_unpresentable exchange_failed rate_limited resume_failed
  ].freeze

  ROUTES = { resolution: 'GET /api/v1/resolution', request: 'POST /api/v1/evidence_requests',
             state: 'GET /api/v1/evidence_requests/{exchange}', preview: 'POST /api/v1/evidence_requests/{exchange}/preview',
             document: 'GET /api/v1/evidence_requests/{exchange}/document', keys: 'GET /auth/public_keys' }.freeze

  def address = Settings.oots_france_url

  def chapter(name) = CHAPTERS.fetch(name)

  def loader_version = Card::LoaderEndpoint::CURRENT_VERSION

  def loader_address(extension)
    "#{address}#{Rails.application.routes.url_helpers.card_loader_path(version: loader_version, extension:)}"
  end

  def loader_integrity(extension) = Card::LoaderEndpoint.integrity(loader_version, extension)

  def excerpt(name) = EXCERPTS.join("#{name}.js").read

  def names(section) = NAMES.fetch(section)

  # Each refusal by its code and its status, as the contract renders it.
  def refusals
    REFUSALS.map do |key|
      [key.to_s, Rack::Utils.status_code(RendersContractRefusals::REFUSALS.fetch(key))]
    end
  end

  def page_example
    <<~HTML
      <head>
        <link rel="stylesheet" href="#{loader_address('css')}"
              integrity="#{loader_integrity('css')}" crossorigin="anonymous">
        <script src="#{loader_address('js')}"
                integrity="#{loader_integrity('js')}" crossorigin="anonymous" defer></script>
      </head>

      <form method="post" action="/case" enctype="multipart/form-data">
        <oots-request-card procedure="#{ProcedureCode::SYSTEM_CHECK}" token-route="/oots/token">
          <label for="diploma">Diplôme</label>
          <input type="file" id="diploma" name="diploma">
        </oots-request-card>
        <noscript>
          <label for="diploma-without-script">Diplôme</label>
          <input type="file" id="diploma-without-script" name="diploma">
        </noscript>
        <button type="submit">Envoyer</button>
      </form>
    HTML
  end

  def events_example
    <<~JS
      const card = document.querySelector('oots-request-card')

      card.addEventListener('oots:state', (event) => {
        // { exchange, status }, à chaque changement d'état
        // { exchange, status, awaitingUser: true } tant que le document attend l'accord de l'usager
      })
      card.addEventListener('oots:received', (event) => {
        // { exchange, conversation, format }
      })
      card.addEventListener('oots:no-document', (event) => {
        // { status } : declined, unmatched, deferred ou failed
        // { status: 'unavailable', reason } : reason donne la cause, voir le tableau
      })
    JS
  end
end
