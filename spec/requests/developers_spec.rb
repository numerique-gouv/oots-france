require 'rails_helper'

RSpec.describe 'Developers' do
  def page = response.parsed_body

  def section(id) = page.at_css("main section##{id}")

  def main_text = page.at_css('main').text.squish

  # What a reader without the Node kit reads: the page, its blocks set apart for
  # the kit removed.
  def text_without_kit(node)
    node = node.dup
    node.css('.developers-kit').each(&:remove)
    node.text.squish
  end

  describe 'GET /developpeurs' do
    before { get developers_path }

    # CA1
    it 'renders without a session, under the menu of the public site' do
      expect(response).to have_http_status(:ok)
      expect(page.at_css('html')['lang']).to eq('fr')
      expect(page.css('nav.fr-nav a').map { [it['href'], it.text.squish] }).to eq([
        [root_path, "Présentation d'OOTS"], [available_evidence_index_path, 'Justificatifs disponibles'],
        [onboarding_path, 'Se raccorder'], [developers_path, 'Développeurs'], ['/demonstration', 'Démo'],
      ])
      expect(page.css('nav.fr-nav a[aria-current="page"]').map { it.text.squish }).to eq(['Développeurs'])
    end

    # CA2
    it 'lays out the sections of the mock-up in its order' do
      expect(page.at_css('main h1').text.squish).to eq('Intégrer OOTS dans votre démarche')
      expect(page.css('main h2').map { it.text.squish }).to eq([
        'Démarrage rapide', "Référence de l'API", "Guide d'intégration", "Vue d'ensemble",
        'Démarrage rapide', "Référence de l'API", 'Environnements', 'Ce que fait le kit Node',
        'Ce qui reste à votre charge', 'Quel que soit votre langage',
      ])
      expect(section('assemblage').css('ol > li').size).to eq(5)
      expect(section('demarrage').css('ol.public-site-steps > li > div > h3').map { it.text.squish }).to eq([
        "Demandez l'accès à l'acceptation", 'Générez votre clé', 'Ajoutez les routes et la carte',
        'Recevez votre premier justificatif de test',
      ])
    end

    # CA2
    it 'needs Node for none of the four steps: npm and npx only appear in a block given for the kit' do
      steps = section('demarrage').css('ol.public-site-steps > li')

      expect(steps.map { text_without_kit(it) }).to all(satisfy { !it.match?(/\bnp[mx]\b/) })
      expect(section('demarrage').css('.developers-kit').map { it.text.squish })
        .to all(start_with('Avec le kit Node'))
      expect(section('demarrage').css('.developers-kit code').map(&:text))
        .to eq([DeveloperGuide::KIT_INSTALLATION,
                'npx --no oots-france key   # écrit la clé dans .env, sous OOTS_SIGNING_KEY',
                'npx --no oots-france check --keys https://portail.example.fr/auth/public_keys'])
    end

    # CA4
    it 'leads to the description of the contract rather than listing its fields' do
      expect(section('reference').css('a').pluck('href')).to include(api_documentation_path, api_description_path)
      expect(main_text).not_to include('procedureCode', 'requirementId', 'familyName', 'levelOfAssurance')
    end

    # CA6
    it 'gives the address of the deployment serving it' do
      allow(Settings).to receive(:oots_france_url).and_return('https://oots.exemple.fr')
      get developers_path

      name, address = section('environnements').at_css('tbody tr').css('th, td').map { it.text.squish }

      expect(name).to start_with('Acceptation')
      expect(address).to eq('https://oots.exemple.fr')
    end

    # CA7
    it 'leads to the integration guide' do
      expect(page.css('main a').pluck('href')).to include(developers_integration_path)
    end

    # CA14
    it 'asks the team by mail, names the identity sealed by the server and then the sandbox, in that order' do
      first_step = section('demarrage').css('ol.public-site-steps > li')[0]
      fourth_step = text_without_kit(section('demarrage').css('ol.public-site-steps > li')[3])
      acceptance = section('environnements').at_css('tbody tr').text.squish

      expect(first_step.css('a').pluck('href')).to include(ApplicationHelper::TEAM_MAIL_ADDRESS, provider_space_root_path)
      expect(first_step.text.squish).to include('403 unknown_requester', 'la démarche de test 00')
      expect(fourth_step).to include(
        'FR - Test with preview, without reauthentication', 'preview à false', 'dispense de prévisualisation',
        '(TEST) Test Requirement', 'la démarche 00'
      )
      expect(fourth_step.index('génère lui-même le jeton du bénéficiaire avec une identité de test')).to be < fourth_step.index('bac à sable')
      expect(acceptance.index('identité de test générée par votre serveur')).to be < acceptance.index('bac à sable')
    end

    # OOTS-497 CA1, CA2, CA3, where no test service provider exists.
    it 'says the refusal before 00 in production, and asks for the origin of each page and a key served over public HTTPS' do
      with_environment('COMMON_SERVICES_ENVIRONMENT' => 'prod') { get developers_path }
      first_step = section('demarrage').css('ol.public-site-steps > li')[0].text.squish

      expect(first_step).to include("l'origine de chaque page qui affichera la carte", 'HTTPS depuis Internet')
      expect(first_step.index('403 unknown_requester')).to be < first_step.index('la démarche de test 00')
      expect(main_text).not_to include("d'office")
    end

    # OOTS-500 CA7, CA12: outside production, the trial first, then the registration.
    it 'gives the test identifier and key, names 00 and localhost, then says what a registration brings' do
      steps = section('demarrage').css('ol.public-site-steps > li')
      first_step = steps[0].text.squish

      expect(first_step).to include(TestRequester::ID, 'la démarche de test 00', 'http://localhost', 'http://127.0.0.1')
      expect(JSON.parse(steps[0].at_css('pre code').text)).to eq(TestRequester::SIGNING_KEY)
      expect(steps[0].at_css('figcaption').text.squish).to eq("Clé de test, publique : elle ne sert qu'à essayer l'acceptation.")
      expect(first_step.index(TestRequester::ID)).to be < first_step.index('403 unknown_requester')
      expect(first_step).to include("l'origine de chaque page qui affichera la carte", 'HTTPS depuis Internet')
      expect(steps[3].text.squish).to include('preview à false suppose une inscription')
      expect(main_text).not_to include('SIRET', "d'office")
    end

    # OOTS-500 CA6, CA12.
    {
      'joins the directories of production' => { 'COMMON_SERVICES_ENVIRONMENT' => 'prod' },
      'joins an API Particulier other than its staging' => { 'API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr' },
    }.each do |what, environment|
      it "shows neither the test identifier nor its key where the deployment #{what}" do
        with_environment(environment) { get developers_path }
        steps = section('demarrage').css('ol.public-site-steps > li')

        expect(main_text).not_to include(TestRequester::ID, TestRequester::SIGNING_KEY['d'])
        expect(steps[0].at_css('p').text.squish).to start_with('Sans inscription, vos demandes sont refusées')
        expect(steps[3].text.squish).not_to include('suppose une inscription')
      end
    end

    # OOTS-497 CA4
    it 'names the requirement to give the card, and where to read its identifier' do
      fourth_step = section('demarrage').css('ol.public-site-steps > li')[3]

      expect(fourth_step.text.squish).to include('requirement', '(TEST) Test Requirement', 'GET /api/v1/resolution')
      expect(fourth_step.css('a').pluck('href')).to include(api_documentation_path)
    end

    # OOTS-497 CA12, CA13
    it 'names the acceptance as the header does, and says where to read what the directories publish' do
      environments = section('environnements')

      expect(environments.at_css('tbody tr th').text.squish).to include("« #{I18n.t('layouts.header.badge')} »")
      expect(environments.css('a').pluck('href')).to include(available_evidence_index_path)
      expect(environments.text.squish).to include('annuaires de production', 'GET /api/v1/resolution')
    end

    it 'says nothing the repository does not establish' do
      expect(main_text).not_to include(
        "formulaire d'accès", 'ne réessaie pas', 'faux FranceConnect+', 'SIRET', 'une seule fois',
        'efface'
      )
      expect(main_text).not_to match(/oots-france check(?! --keys)/)
      expect(main_text).not_to match(/\bnpx (?!--no )|\bnpm (?:install|i) (?!--install-links )/)
    end

    it 'offers no form, and reads nothing over the network to render' do
      expect(page.css('main form, main input')).to be_empty
      expect(a_request(:any, /./)).not_to have_been_made
    end
  end

  # CA1
  describe 'GET /developpeurs in English' do
    before do
      get developers_path(locale: 'en')
      follow_redirect!
    end

    it 'names the pages of its menu in English' do
      expect(page.css('nav.fr-nav a').map { it.text.squish }).to eq(['About OOTS', 'Available evidence', 'Connecting', 'Developers', 'Demo'])
    end

    it 'says it all in English, but in its examples of code' do
      expect(page.at_css('html')['lang']).to eq('en')
      expect(page.at_css('main h1').text.squish).to eq('Integrate OOTS into your procedure')
      main = page.at_css('main').dup
      main.css('pre, code').each(&:remove)

      expect(main.text.squish).not_to include('démarche', 'justificatif', 'acceptation', 'usager', 'Accueil')
    end

    # OOTS-500 CA7, CA12.
    it 'gives the test identifier and key, and says that waiving the preview requires a registration, in English' do
      steps = section('demarrage').css('ol.public-site-steps > li')

      expect(steps[0].text.squish).to include(TestRequester::ID, 'test procedure 00', 'http://localhost')
      expect(steps[0].at_css('pre code')).to be_present
      expect(steps[3].text.squish).to include('set to false requires a registration')
      expect(main_text).not_to include('SIRET')
    end

    # OOTS-497 CA15
    it 'says the origin of the pages and the name the header gives the acceptance, in English' do
      expect(section('demarrage').text.squish).to include('the origin of each page that will show the card')
      expect(section('environnements').at_css('tbody tr th').text.squish).to include('“Pre-production”')
    end
  end
end
