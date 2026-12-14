# What the developer pages say of the deployment serving them: its address,
# the latest card loader it serves and the digests that pin it, the page a
# portal writes around the card, and the excerpts of the two example servers.
#
# The excerpts are copies of `kits/node/exemples/*/serveur.js`, which the image
# leaves out: `spec/presenters/developer_guide_spec.rb` keeps them identical to
# the code the kit's CI runs.
class DeveloperGuide
  EXCERPTS = Rails.root.join('app/presenters/developer_guide')

  KIT_DIRECTORY = "#{ApplicationHelper::REPOSITORY_ADDRESS}/tree/main/kits/node".freeze
  BARE_EXAMPLE = "#{ApplicationHelper::REPOSITORY_ADDRESS}/blob/main/kits/node/exemples/sans-le-kit/serveur.js".freeze
  JOSE = 'https://github.com/panva/jose'.freeze
  FRANCE_CONNECT_SANDBOX = 'https://docs.partenaires.franceconnect.gouv.fr/fs/devenir-fs/projet-bac-a-sable-fcplus/'.freeze

  TDD = 'https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages'.freeze
  CHAPTERS = { general: "#{TDD}/973932933", request: "#{TDD}/973932961", preview: "#{TDD}/973932935",
               matching: "#{TDD}/973932924" }.freeze

  # The refusals the guide names, among those the contract renders.
  REFUSALS = %i[invalid_token unknown_requester procedure_not_registered exemption_not_declared
                unknown_evidence_type evidence_erased common_services_refused].freeze

  ROUTES = { resolution: 'GET /api/v1/resolution', request: 'POST /api/v1/demandes',
             state: 'GET /api/v1/demandes/{echange}', preview: 'POST /api/v1/demandes/{echange}/previsualisation',
             document: 'GET /api/v1/demandes/{echange}/document', keys: 'GET /auth/cles_publiques' }.freeze

  def address = Settings.oots_france_url

  def chapter(name) = CHAPTERS.fetch(name)

  # The newest one: a new loader is served beside the old ones, and a portal
  # starting today takes it.
  def loader_version = Card::LoaderEndpoint::VERSIONS.last

  def loader_address(extension)
    "#{address}#{Rails.application.routes.url_helpers.card_loader_path(version: loader_version, extension:)}"
  end

  def loader_integrity(extension) = Card::LoaderEndpoint.integrity(loader_version, extension)

  def excerpt(name) = EXCERPTS.join("#{name}.js").read

  # Each refusal by its code and its status, as the contract renders it.
  def refusals
    REFUSALS.map do |key|
      refusal = RendersContractRefusals::REFUSALS.fetch(key)
      [refusal.code, Rack::Utils.status_code(refusal.status)]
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

      <form method="post" action="/dossier" enctype="multipart/form-data">
        <oots-justificatif demarche="#{ProcedureCode::SYSTEM_CHECK}" jeton="/oots/jeton">
          <label for="diplome">Diplôme</label>
          <input type="file" id="diplome" name="diplome">
        </oots-justificatif>
        <noscript>
          <label for="diplome-sans-script">Diplôme</label>
          <input type="file" id="diplome-sans-script" name="diplome">
        </noscript>
        <button type="submit">Envoyer</button>
      </form>
    HTML
  end

  def events_example
    <<~JS
      const carte = document.querySelector('oots-justificatif')

      carte.addEventListener('oots:etat', (evenement) => {
        // { echange, statut }, à chaque changement d'état
      })
      carte.addEventListener('oots:recu', (evenement) => {
        // { echange, conversation, format }
      })
      carte.addEventListener('oots:sans-document', (evenement) => {
        // { statut } : declined, unmatched, deferred, failed ou indisponible
      })
    JS
  end
end
