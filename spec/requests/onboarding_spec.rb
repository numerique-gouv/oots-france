require 'rails_helper'

RSpec.describe 'Onboarding' do
  def page = response.parsed_body

  def section(id) = page.at_css("main section##{id}")

  def main_text = page.at_css('main').text.squish

  describe 'GET /raccorder' do
    before { get onboarding_path }

    # CA1
    it 'renders without a session, under the header and the footer of the public site' do
      expect(response).to have_http_status(:ok)
      expect(page.at_css('html')['lang']).to eq('fr')
      expect(page.css('nav.fr-nav a').map { [it['href'], it.text.squish] }).to include([onboarding_path, 'Se raccorder'])
      expect(page.at_css('footer').text).to include('Service opéré par la direction interministérielle du numérique')
    end

    # CA3
    it 'lays out the catchline, then the six sections of the mock-up in its order' do
      expect(page.at_css('main h1').text.squish)
        .to eq("Vos usagers européens n'ont plus à vous fournir leurs justificatifs étrangers")
      expect(page.css('main h2').map { it.text.squish }).to eq([
        'Où en est le service', 'Votre démarche est concernée si…', 'Ce que vous faites, ce que nous faisons',
        'Le parcours de raccordement, en cinq étapes', 'Ce que voit votre usager', 'Questions fréquentes',
      ])
      expect(section('concerne').css('h3').map { it.text.squish }).to eq([
        "Elle figure à l'annexe II du règlement", "Elle reçoit des usagers d'autres pays",
        "Elle leur demande une pièce délivrée à l'étranger",
      ])
      expect(section('partage').css('h3').map { it.text.squish })
        .to eq(['De votre côté', 'Du nôtre', "Ce qu'il vous faut avant de commencer"])
      expect(section('parcours').css('ol > li').size).to eq(5)
      expect(section('faq').css('.fr-accordion').size).to eq(4)
    end

    it 'leads each of its in-page links to a section it carries' do
      targets = page.css('main a[href^="#"]').pluck('href').map { it.delete_prefix('#') }

      expect(targets).to eq(%w[concerne parcours])
      expect(targets.reject { page.at_css("[id='#{it}']") }).to be_empty
    end

    # CA4
    it 'says where the service stands' do
      expect(section('etat').text.squish)
        .to include('en préproduction', 'que sur des données de test', 'après son homologation de sécurité')
    end

    # CA5
    it 'lists four prerequisites, the second being the eIDAS gateway, not enabled by default' do
      prerequisites = section('prerequis').css('li').map { it.text.squish }

      expect(prerequisites.size).to eq(4)
      expect(prerequisites[0]).to include('SIRET')
      expect(prerequisites[1]).to include('passerelle eIDAS', "n'est pas activée par défaut")
      expect(prerequisites[2]).to include('HTTPS')
      expect(prerequisites[3]).to include('un composant à poser et deux routes serveur', 'quel que soit votre langage')
    end

    # CA6
    it 'leads from the third test to the page of available evidence' do
      expect(section('concerne').css('li')[2].css('a').pluck('href')).to eq([available_evidence_index_path])
    end

    # CA7
    it 'requests access by writing to the team, and says so in the second step' do
      expect(section('parcours').css('a').map { [it.text.squish, it['href']] })
        .to include(["Demander l'accès à l'acceptation", ApplicationHelper::TEAM_MAIL_ADDRESS])
      second_step = section('parcours').css('ol > li')[1].text.squish
      expect(second_step).to include("Écrivez à l'équipe", "l'adresse de l'acceptation")
      expect(second_step).not_to match(/formulaire/i)
    end

    # CA19 of OOTS-348: the space exists, and the second step leads to it.
    it 'leads from the second step to the service provider space, without saying it in preparation' do
      second_step = section('parcours').css('ol > li')[1]

      expect(second_step.css('a').map { [it.text.squish, it['href']] })
        .to eq([['espace du fournisseur de service', '/espace-fournisseur']])
      expect(second_step.text).not_to include('en préparation')
    end

    # CA8
    it 'leads to the demonstration where a FranceConnect+ is declared' do
      expect(section('parcours').css('a').map { [it.text.squish, it['href']] })
        .to include(["Voir l'usager faire la démarche (démo)", '/demonstration'])
    end

    # CA7 of OOTS-353
    it 'leads the developer to the developer page, from its button and from the quick start of the third step' do
      expect(section('parcours').css('a').map { [it.text.squish, it['href']] })
        .to include(['Transmettre à mon développeur', developers_path])
      expect(section('parcours').css('ol > li')[2].css('a').map { [it.text.squish, it['href']] })
        .to eq([['démarrage rapide', developers_path(anchor: 'demarrage')]])
    end

    # CA8 of OOTS-353
    it 'says nothing in preparation, and the evidence delivered where the team registers' do
      expect(main_text).not_to include('en préparation', 'formulaire')
      expect(section('parcours').css('ol > li')[1].text.squish)
        .to include("Le justificatif est déposé sur l'adresse de réception (webhook) qu'elle inscrit si vous en " \
                    'déclarez une, facultative : sans elle, votre serveur le récupère par ' \
                    'GET /api/v1/evidence_requests/{exchange}/document dans les vingt-quatre heures.')
      expect(section('faq').at_css('#faq-received').text.squish).to include("l'adresse de réception (webhook) que l'équipe inscrit")
    end

    # CA10 of OOTS-357: the withdrawal is delivered, and no longer said in preparation.
    it 'says the evidence withdrawn by the server without a reception address' do
      received = section('faq').at_css('#faq-received').text.squish

      expect(received).to include('sans adresse de réception, récupéré par votre serveur dans les vingt-quatre heures')
    end

    # CA15 of OOTS-394.
    it 'says the evidence kept encrypted twenty-four hours, which the user opens from the card' do
      expect(section('faq').at_css('#faq-received').text.squish)
        .to include("OOTS-France le garde chiffré vingt-quatre heures dans tous les cas, et l'usager peut " \
                    "l'ouvrir depuis la carte OOTS")
    end

    # OOTS-497 CA14
    it 'says what changes in production besides the address' do
      last_step = section('parcours').css('ol > li')[4].text.squish

      expect(last_step).to include('FranceConnect+ de production', 'démarche de test 00', 'identifiants de production')
      expect(last_step).not_to include("rien d'autre")
    end

    it 'offers no form, and reads nothing over the network to render' do
      expect(page.css('form, input, button[type="submit"]')).to be_empty
      expect(a_request(:any, /./)).not_to have_been_made
    end
  end

  # CA8
  describe 'on a deployment that declares no FranceConnect+' do
    before do
      allow(Settings).to receive(:france_connect_instances).and_return([])
      get onboarding_path
    end

    it 'offers no way to the demonstration' do
      expect(page.css('main a').pluck('href')).not_to include('/demonstration')
      expect(page.at_css('main').text).not_to include('(démo)')
    end
  end

  # CA15
  describe 'the retention of the exchange log' do
    before do
      stub_const('AuditEvent::RETENTION', 18.months)
      get onboarding_path
    end

    it 'states the duration the code applies, and the floor the law sets' do
      expect(section('faq').at_css('#faq-data').text.squish).to end_with('la conserve chiffrée 18 mois.')
      expect(section('partage').text.squish).to include('au moins douze mois')
      expect(page.at_css('main').text).not_to include('article 17')
    end
  end

  # CA2
  describe 'GET /raccorder in English' do
    before do
      get onboarding_path(locale: 'en')
      follow_redirect!
    end

    # CA15 of OOTS-394.
    it 'says the evidence kept encrypted twenty-four hours, which the user opens from the card' do
      expect(section('faq').at_css('#faq-received').text.squish)
        .to include('OOTS-France keeps it encrypted for twenty-four hours in every case, and the user can open it ' \
                    'from the OOTS card')
    end

    # OOTS-497 CA15
    it 'says what changes in production besides the address, in English' do
      expect(section('parcours').css('ol > li')[4].text.squish).to include('production FranceConnect+', 'production identifiers')
    end

    it 'says it all in English' do
      expect(page.at_css('html')['lang']).to eq('en')
      expect(page.at_css('main h1').text.squish)
        .to eq('Your European users no longer have to hand you their foreign evidence')
      expect(main_text).not_to include(
        'démarche', 'justificatif', 'acceptation', 'Questions fréquentes', 'en préparation', 'usager'
      )
      expect(main_text).not_to include('in preparation')
      expect(page.css('main a[href^="https://eur-lex"]').pluck('href')).to all(include('/EN/'))
    end
  end
end
