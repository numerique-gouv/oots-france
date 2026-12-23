require 'rails_helper'

RSpec.describe 'Developers::Integrations' do
  def page = response.parsed_body

  def section(id) = page.at_css("main section##{id}")

  def main_text = page.at_css('main').text.squish

  def page_example = Nokogiri::HTML(section('page').at_css('pre').text)

  describe 'GET /developpeurs/integration' do
    before { get developers_integration_path }

    # CA1
    it 'renders without a session, under the menu of the public site' do
      expect(response).to have_http_status(:ok)
      expect(page.css('nav.fr-nav a').pluck('href')).to include(developers_path)
      expect(page.css('main .fr-breadcrumb a').pluck('href').compact).to eq([root_path, developers_path])
    end

    # CA3
    it 'lists the eight entries of the mock-up, the server in its language before the Node kit' do
      entries = page.css('.fr-sidemenu__link').map { [it['href'], it.text.squish] }

      expect(entries).to eq([
        ['#deroule', 'Le parcours'], ['#page', '1. Dans votre page'], ['#serveur', '2. Sur votre serveur, dans votre langage'],
        ['#kit', '3. Avec le kit Node'], ['#api', "4. Sans la carte : l'API"], ['#previsualisation', 'La prévisualisation'],
        %w[#erreurs Erreurs], ['#detention', 'Qui détient quoi'],
      ])
      expect(entries.reject { |href, _| section(href.delete_prefix('#')) }).to be_empty
    end

    # CA7 of OOTS-496
    it 'explains under each excerpt section the names its excerpts do not define' do
      expect(section('serveur').css('li code:first-child').map(&:text)).to eq(DeveloperGuide::NAMES[:server])
      expect(section('kit').css('li code:first-child').map(&:text)).to eq(DeveloperGuide::NAMES[:kit])
    end

    # CA3, CA11
    it 'shows a page that carries the loader and nothing else of a script' do
      example = page_example
      loader = example.css('script').sole
      stylesheet = example.at_css('head link[rel="stylesheet"]')
      version = Card::LoaderEndpoint::CURRENT_VERSION

      expect(loader['src']).to end_with("/card/#{version}/loader.js")
      expect(loader['integrity']).to eq(Card::LoaderEndpoint.integrity(version))
      expect(stylesheet['href']).to end_with("/card/#{version}/loader.css")
      expect(stylesheet['integrity']).to eq(Card::LoaderEndpoint.integrity(version, 'css'))
      expect(example.at_css('oots-request-card').attributes.keys).to eq(%w[procedure token-route])
      expect(example.at_css('oots-request-card input[type="file"]')).to be_present
      expect(section('page').at_css('pre').text).to include('<noscript>')
    end

    # OOTS-505 CA1, CA2, CA4, CA5
    it 'colours every block of code on the server, the page example as HTML, without a script more' do
      blocks = page.css('main pre')
      example = section('page').at_css('pre')

      expect(blocks).to all(satisfy { it.at_css('span[class]') })
      expect(page.css('main pre[style], main pre [style]')).to be_empty
      expect(example.css('span.nt').map(&:text).join).to include('<noscript>', '<oots-request-card')
      expect(example.css('span.na').map(&:text)).to include('procedure=', 'token-route=')
      expect(page.css('script[src]').pluck('src')).to all(match(%r{\A/assets/dsfr\.(no)?module\.min-}))
      expect(JSON.parse(page.at_css('script[type="importmap"]').text)['imports'].keys)
        .to all(satisfy { !it.match?(/highlight|prism|rouge/i) })
    end

    # OOTS-505 CA3, CA8
    it 'keeps the text of each block, its caption and its focus' do
      guide = DeveloperGuide.new
      excerpts = %i[bare_tokens bare_token_route bare_exchange_check bare_delivery bare_withdrawal bare_submission]

      expect(page.css('main pre').map(&:text)).to eq([
        guide.page_example, guide.events_example, *excerpts.map { guide.excerpt(it) },
        DeveloperGuide::KIT_INSTALLATION, guide.excerpt(:kit_configuration), guide.excerpt(:kit_routes),
      ])
      expect(page.css('main pre').pluck('tabindex')).to all(eq('0'))
      expect(section('page').at_css('figure.developers-code > figcaption').text)
        .to eq(I18n.t('developers.integrations.show.page.example'))
    end

    # CA11; OOTS-493 CA10: `country`, optional
    it 'names no attribute of the element but its six, and says the field and the policy' do
      rows = section('page').css('table').first.css('tbody tr')
      expect(rows.map { it.at_css('th code').text }).to eq(%w[procedure token-route requirement lang country exchange])
      expect(rows[4].text.squish).to include('non', 'Par défaut, la France')
      expect(main_text).not_to include('country=')
      expect(section('page').text.squish).to include(
        'dix secondes', 'script-src', 'style-src', 'frame-src', 'frame-ancestors', 'oots_exchange'
      )
    end

    # CA3
    it 'gives the three events as optional' do
      expect(section('page').text.squish).to include('Facultatif : écouter les événements')
      expect(section('page').css('pre').last.text).to include('oots:state', 'oots:received', 'oots:no-document')
    end

    # OOTS-499 CA9.
    it 'names each reason of an unavailable card and the wait for the user, and leaves any other way to the portal' do
      reasons = section('page').css('table').last.css('tbody th code').map(&:text)

      expect(reasons).to eq(DeveloperGuide::REASONS)
      expect(reasons.size).to eq(15)
      expect(section('page').css('pre').last.text).to include('reason', 'awaitingUser')
      expect(section('page').text.squish).to include('awaitingUser: true', 'en dehors de la carte')
      expect(section('page').css('a').pluck('href')).to include(DeveloperGuide::CHAPTERS[:general])
    end

    # CA4
    it 'leads to the description of the contract rather than listing its fields' do
      expect(section('api').css('a').pluck('href')).to include(api_documentation_path)
      expect(section('api').text).not_to include('procedureCode', 'requirementId', 'evidenceTypeId')
    end

    # CA8
    it 'gives the sentence that explains OOTS, in French and in English' do
      sentences = section('page').css('blockquote').map { [it['lang'], it.text.squish] }

      expect(sentences.map(&:first)).to eq(%w[fr en])
      expect(sentences.first.last).to include('« Once-Only » (OOTS)')
      expect(sentences.last.last).to include('Once-Only Technical System (OOTS)')
    end

    # CA9
    it 'names the links of the received card, and the evidence kept twenty-four hours, pushed or not' do
      custody = section('detention').text.squish

      expect(section('deroule').text.squish).to include('« Ouvrir le document » et un bouton de téléchargement', '« Télécharger » et le nom du fichier')
      expect(custody).to include('24 heures', 'chiffré', "qu'il vous ait été envoyé ou non",
        "que l'usager ouvre depuis la carte")
      expect(main_text).not_to include('une seule fois', 'efface au premier', 'effacé au premier', 'retiré une fois')
    end

    # CA10
    it 'seals a call token only for an exchange of the session, and says why' do
      server = section('serveur')

      expect(server.text.squish).to include("Ce jeton d'appel donne accès au document")
      expect(server.css('pre').map(&:text).join).to include(
        "app.post('/oots/token'", 'exchangeOfCase(req.body.exchange, current.reference)',
        'if (read.body.reference !== reference) return { refusal: 403 }'
      )
      expect(server.text.squish).to include('jamais depuis la page', 'heldUntil')
    end

    # CA14
    it 'names only refusals the description of the contract carries' do
      described = Rails.root.join('docs/openapi.yml').read
      named = section('erreurs').css('tbody code').map(&:text)

      expect(named).to eq(DeveloperGuide.new.refusals.map(&:first))
      expect(named.reject { described.include?(it) }).to be_empty
    end

    # CA14
    it 'says nothing the repository does not establish' do
      expect(main_text).not_to include(
        "formulaire d'accès", 'ne réessaie pas', 'passerelle_injoignable', 'exigence_hors_demarche',
        'type_non_publie', 'faux FranceConnect+', 'rattaché par'
      )
      expect(main_text).not_to match(/oots-france check(?! --keys)/)
      expect(main_text).not_to match(/\bnpx (?!--no )|\bnpm (?:install|i) (?!--install-links )/)
    end

    # OOTS-497 CA5, CA6
    it 'leads the procedure to the list of the TDD, and warns against a required field in the card' do
      procedure = section('page').css('table').first.css('tbody tr').first

      expect(procedure.css('a').pluck('href')).to eq([DeveloperGuide::PROCEDURES_LIST])
      expect(procedure.text.squish).to include('00')
      expect(section('page').text.squish).to include('Ne mettez pas required')
    end

    # OOTS-497 CA7, CA9, CA11
    it 'says the polling of the card, why the example sends no eIDAS identifier, and an exchange still running' do
      server = section('serveur')

      expect(server.text.squish).to include('toutes les deux secondes', 'eidasIdentifier', "Un échange encore en cours à l'envoi")
      expect(server.css('a').pluck('href')).to include(api_documentation_path)
    end

    # OOTS-497 CA8
    it 'names an unreachable key set among the refusals' do
      rows = section('erreurs').css('tbody tr').map { it.css('td').first(2).map { |cell| cell.text.squish } }

      expect(rows).to include(%w[502 requester_keys_unreachable])
    end

    it 'shows how to install the kit before its excerpts' do
      expect(section('kit').css('code').first.text).to eq(DeveloperGuide::KIT_INSTALLATION)
    end
  end

  # CA1
  describe 'GET /developpeurs/integration in English' do
    before do
      get developers_integration_path(locale: 'en')
      follow_redirect!
    end

    it 'says it all in English, but in its examples of code and the French sentence' do
      main = page.at_css('main').dup
      main.css('pre, code, [lang="fr"]').each(&:remove)

      expect(page.at_css('html')['lang']).to eq('en')
      expect(main.text.squish).not_to include('démarche', 'justificatif', 'usager', 'Accueil', 'Dans ce guide')
      expect(section('deroule').text.squish).to include('“Open the document” and a download button', '“Download” and the file name')
    end

    # OOTS-497 CA15
    it 'warns against a required field and names an unreachable key set, in English' do
      expect(section('page').text.squish).to include('Do not put required')
      expect(section('erreurs').text.squish).to include('cannot read your public key')
    end

    # OOTS-499 CA9.
    it 'names each reason of an unavailable card in English' do
      table = section('page').css('table').last

      expect(table.css('tbody th code').map(&:text)).to eq(DeveloperGuide::REASONS)
      expect(table.text.squish).to include('Cause and fix', 'Your token route returned no token')
      expect(section('page').text.squish).to include('awaitingUser: true', 'outside the card')
    end
  end
end
