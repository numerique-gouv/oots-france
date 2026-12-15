# The public entrance of the demonstration procedure, walked by a visitor who
# holds no session of the console. The walk itself is the console's, and its
# steps in `procedure_steps.rb` serve both actors.
Étantdonné('un visiteur sans session de l\'espace d\'administration') do
  @browser = DemoBrowser.new(procedure_url)
  @root = '/demonstration'
end

Quand('le visiteur ouvre la démarche de démonstration depuis la page d\'accueil du site') do
  @browser.visit('/')
  link = Nokogiri::HTML(@browser.body).css('header .fr-nav__link').find { |candidate| candidate.text.strip == 'Démo' } ||
         raise("Aucun lien « Démo » dans l'en-tête : #{@browser.body}")

  @browser.visit(link['href'])
end

Alors('le visiteur arrive sur l\'écran du choix de la version, sous le bandeau de démonstration') do
  page = Nokogiri::HTML(@browser.body)

  expect(URI.parse(@browser.current_url).path).to eq(procedure_root)
  expect(page.at_css('.fr-notice--info .fr-notice__title')&.text&.strip).to eq('Démonstration — données fictives')
  expect(page.css('.fr-card__title a').map { |card| card.text.strip }).to include('OOTS 2.0', 'OOTS 1.2')
end

# Under the SIRET of the public entrance, registered under a name of its own,
# distinct from the console's.
Alors('le journal des échanges contient le départ de la requête, envoyée par la démarche de démonstration publique') do
  departure = request_departure

  expect(departure.evidence_requester_id).to eq(Demo::Entrance::PUBLIC.requester_id)
  expect(departure.evidence_requester_id).not_to eq(Demo::Entrance::CONSOLE.requester_id)
  expect(departure.procedure_code).to eq(@procedure)
end

Alors('cette requête nomme le requêteur {string}') do |name|
  expect(Nokogiri::XML(request_departure.regrep_body).text).to include(name)
end
