require 'rails_helper'

RSpec.describe 'AvailableEvidence' do
  let(:page) { response.parsed_body }
  let(:requirement_uuid) { DirectorySnapshots::REQUIREMENT.split('/').last }
  let(:empty_requirement_uuid) { DirectorySnapshots::EMPTY_REQUIREMENT.split('/').last }
  let(:directories) { /oots\.tech\.ec\.europa\.eu/ }

  before do
    stub_code_list(
      countries: { 'AT' => 'Autriche (l’)', 'EL' => 'Grèce (la)', 'FI' => 'Finlande (la)', 'FR' => 'France (la)' },
      country_names: { 'AT' => 'Austria', 'EL' => 'Greece', 'FI' => 'Finland', 'FR' => 'France' },
    )
  end

  def rows_of(country)
    page.css('#detail-par-pays tbody').find { |group| group.at_css('th').text.squish.end_with?(country) }
  end

  describe 'GET /justificatifs_disponibles' do
    # CA11
    context 'without any copy taken' do
      it 'answers 404 on the page of a requirement' do
        get available_evidence_path(requirement_uuid)

        expect(response).to have_http_status(:not_found)
      end

      it 'says in an alert that the data is not available yet, and lists nothing' do
        get available_evidence_index_path

        expect(response).to have_http_status(:ok)
        expect(page.at_css('.fr-alert').text.squish).to eq('Les données des annuaires ne sont pas encore disponibles.')
        expect(page.css('main a[href^="/justificatifs_disponibles/"]')).to be_empty
        expect(page.at_css('main').text).not_to include('Données des annuaires de production au')
      end
    end

    context 'with a copy taken' do
      before { take_snapshot }

      # CA1, CA6, CA7
      it 'offers every requirement of the copy as a card, in alphabetical order, without a form' do
        get available_evidence_index_path

        expect(response).to have_http_status(:ok)
        expect(page.css('#liste-exigences .fr-card__title a').map { [it.text.squish, it['href']] }).to eq([
          ['(TEST) Test Requirement', available_evidence_path(requirement_uuid)],
          ['(TEST) Test Requirement 2', available_evidence_path(empty_requirement_uuid)],
        ])
        expect(page.at_css('input[type=search]')['data-filter-entries-value']).to eq('#liste-exigences > *')
        expect(page.css('form')).to be_empty
        expect(page.at_css('main').text).to include('Données des annuaires de production au 8 novembre 2026')
        expect(a_request(:any, directories)).not_to have_been_made
      end

      it 'names on each card the countries publishing for the requirement, or that none does' do
        get available_evidence_index_path

        first, second = page.css('#liste-exigences .fr-card')
        expect(first.at_css('.fr-card__footer').text.squish)
          .to include('Justificatifs publiés par', 'Autriche', 'Finlande', 'Grèce')
        expect(first.at_css('.fr-card__footer').text).not_to include('France')
        expect(second.at_css('.fr-card__footer').text.squish)
          .to include('Aucun pays ne publie de justificatif pour cette exigence.')
      end

      # The whole card, footer included, leads to the requirement: its
      # countries are plain tags.
      it 'makes the whole card one link to the requirement' do
        get available_evidence_index_path

        card = page.at_css('#liste-exigences .fr-card')
        expect(card['class']).to include('fr-enlarge-link', 'card--whole')
        expect(card.css('a').pluck('href')).to eq([available_evidence_path(requirement_uuid)])
      end

      # RG15: a list of the countries publishing, which narrows the cards
      # together with the search, in the browser.
      it 'offers to narrow the cards to a publishing country' do
        get available_evidence_index_path

        choice = page.at_css('select#filtre-pays')
        expect(choice.css('option').map { [it.text, it['value']] }).to eq([
          ['Tous les pays', ''], ['🇦🇹 Autriche (AT)', 'AT'], ['🇫🇮 Finlande (FI)', 'FI'], ['🇬🇷 Grèce (EL)', 'EL'],
        ])
        expect(page.at_css('input[type=search]')['data-filter-choice-value']).to eq('#filtre-pays')
        expect(page.css('#liste-exigences > div').pluck('data-filter-keys')).to eq(['AT EL FI', ''])
        expect(page.css('main form')).to be_empty
      end

      # CA12
      it 'hangs from the front page, and carries its menu' do
        get available_evidence_index_path

        expect(page.css('.fr-breadcrumb a').map { [it.text.squish, it['href']] })
          .to eq([['Accueil', root_path], ['Justificatifs disponibles', nil]])
        expect(page.css('nav.fr-nav a').map { [it['href'], it.text.squish] }).to eq([
          ['/#comprendre', 'OOTS en bref'], ['/#fonctionnement', 'Comment ça marche'],
          ['/#concerne', 'Êtes-vous concerné ?'], [available_evidence_index_path, 'Justificatifs disponibles'],
          ['/raccorder', 'Se raccorder'], ['/developpeurs', 'Développeurs'], ['/#faq', 'Questions fréquentes'],
          ['/demonstration', 'Démo'],
        ])
      end

      # CA6
      it 'shows no form to an admitted agent nobody named administrator' do
        sign_in
        get available_evidence_index_path

        expect(page.css('main form')).to be_empty
        expect(page.at_css('main').text).not_to include('Mettre à jour')
      end
    end

    # CA9, CA10
    context 'when the administrator reads it' do
      before { sign_in_as_administrator }

      it 'carries the button on the line of the date of the last success, without an alert' do
        take_snapshot
        get available_evidence_index_path

        line = page.at_css('#mise-a-jour')
        expect(line.at_css("form[action='#{available_evidence_refresh_path}'] button").text.squish).to eq('Mettre à jour')
        expect(line.text.squish).to include('Données des annuaires de production au 8 novembre 2026')
        expect(page.css('#echec-mise-a-jour, .fr-callout')).to be_empty
      end

      it 'says when the last attempt failed on an unreachable directory, and why' do
        take_snapshot
        DirectorySnapshot.record_failure!(code: nil, detail: 'Délai dépassé', failed_at: Time.zone.local(2026, 11, 9, 2, 43))
        get available_evidence_index_path

        expect(page.at_css('#mise-a-jour').text.squish).to include('Données des annuaires de production au 8 novembre 2026')
        expect(page.at_css('#echec-mise-a-jour').text.squish).to include(
          'La dernière tentative a échoué le 9 novembre 2026, sans code de refus d\'un annuaire : injoignable', 'Délai dépassé'
        )
      end

      # The first copy is taken by this button.
      it 'carries the button before any copy was taken' do
        get available_evidence_index_path

        expect(page.at_css("#mise-a-jour form[action='#{available_evidence_refresh_path}']")).to be_present
        expect(page.at_css('.fr-alert').text.squish).to eq('Les données des annuaires ne sont pas encore disponibles.')
      end

      it 'names the code a directory refused with' do
        DirectorySnapshot.record_failure!(code: 'DSD:ERR:0003', detail: 'refus',
          failed_at: Time.zone.local(2026, 11, 9, 2, 43))
        get available_evidence_index_path

        expect(page.at_css('#mise-a-jour').text.squish).to include("Aucune mise à jour n'a encore réussi.")
        expect(page.at_css('#echec-mise-a-jour').text.squish).to include("La dernière tentative a échoué le 9 novembre 2026 : un annuaire l'a refusée, code DSD:ERR:0003.")
      end
    end

    # CA10, CA11
    it 'shows a visitor the copy and its date, and nothing of a failure since' do
      take_snapshot
      DirectorySnapshot.record_failure!(code: nil, detail: 'Délai dépassé', failed_at: Time.zone.local(2026, 11, 9, 2, 43))

      get available_evidence_index_path

      expect(page.at_css('main').text).to include('Données des annuaires de production au 8 novembre 2026')
      expect(page.at_css('main').text).not_to include('a échoué', 'injoignable', 'Délai dépassé')
      expect(page.css('#echec-mise-a-jour, form')).to be_empty
    end

    # CA13
    it 'keeps the name the directory publishes on the English page' do
      take_snapshot
      get available_evidence_index_path(locale: 'en')
      follow_redirect!

      expect(page.at_css('h1').text).to eq('Evidence available through OOTS')
      expect(page.css('#liste-exigences .fr-card__title a').map { it.text.squish }).to include('(TEST) Test Requirement')
      expect(page.at_css('main').text).to include('Data of the production directories as of')
    end
  end

  # RG16: the two smoke-test requirements of the production directories, under
  # the nil and the max UUID, are not shown; the evidence types titled « test »
  # elsewhere are.
  context 'with the smoke tests of the directories in the copy' do
    before { take_snapshot(smoke_tests: true) }

    it 'lists neither of the two requirements' do
      get available_evidence_index_path

      expect(page.css('#liste-exigences .fr-card')).to be_empty
      expect(page.at_css('#aucune-exigence')['hidden']).to be_nil
    end

    it 'answers 404 for a smoke-test requirement' do
      get available_evidence_path('00000000-0000-0000-0000-000000000000')

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'GET /justificatifs_disponibles/:requirement_id' do
    before { take_snapshot }

    # CA2, CA4, CA6
    it 'details country by country what the directories publish, without asking them' do
      get available_evidence_path(requirement_uuid)

      expect(response).to have_http_status(:ok)
      expect(page.css('#detail-par-pays tbody th').map { it.text.squish })
        .to eq(['🇦🇹 Autriche', '🇫🇮 Finlande', '🇫🇷 France', '🇬🇷 Grèce'])
      expect(page.at_css('#detail-par-pays tbody th span')['aria-hidden']).to eq('true')
      expect(page.css('form')).to be_empty
      expect(a_request(:any, directories)).not_to have_been_made
      expect(page.at_css('main').text).not_to include('Publié', 'Brouillon', 'En revue', 'Mise en service prévue')
    end

    # CA2: every format of every distribution, and the titles in each language.
    it 'names the publisher and every format of the data services' do
      get available_evidence_path(requirement_uuid)

      austria = rows_of('Autriche')
      row = austria.css('tr').find { it.text.include?('Test Evidence Austria (AT)') }
      expect(row.text).to include('Test Nachweisart Österreich (AT)', 'Test Evidence Provider Austria (AT)')
      expect(row.css('abbr').map { [it.text, it['title']] })
        .to eq([%w[JSON application/json], %w[XML application/xml], %w[PDF application/pdf]])
      expect(row.at_css('.fr-badge--success').text).to eq('En service')
    end

    # CA2: the lists of one country are alternatives, the types of one list required together.
    # A combination of one type says nothing a reader needs: the sentence is
    # kept for two types and more.
    it 'announces a combination of several evidence types, and only those' do
      get available_evidence_path(requirement_uuid)

      announced = rows_of('Grèce').css('td').select { it.text.include?('exigée d\'un bloc') }
      expect(announced.map { it.text.squish }).to eq(["Combinaison Compound test evidence, exigée d'un bloc"])
      expect(rows_of('Grèce').at_css('th')['rowspan']).to eq('5')
      expect(rows_of('Finlande').text).not_to include('Combinaison')
    end

    # CA2: what the Data Service Directory refuses is said on the line of the country.
    it 'says each refusal of the Data Service Directory, and each NoMatch, without an alert' do
      get available_evidence_path(requirement_uuid)

      expect(rows_of('Finlande').text.squish)
        .to include('Aucun data service inscrit pour ce justificatif (DSD:ERR:0001).', 'Non inscrit')
      expect(rows_of('Grèce').text.squish).to include('demande une précision sur l\'usager', 'DSD:ERR:0005')
      expect(rows_of('France').text.squish)
        .to include('Ce pays déclare ne délivrer aucun justificatif pour cette exigence.', 'No such evidence in France')
      expect(page.css('.fr-alert')).to be_empty
    end

    it 'says a type the Data Service Directory does not know' do
      DirectorySnapshot.delete_all
      take_snapshot(data_services: { '19f0783e' => unknown_evidence_type_answer })
      get available_evidence_path(requirement_uuid)

      expect(rows_of('Finlande').text.squish).to include('ne connaît pas ce justificatif (DSD:ERR:0002)')
    end

    # CA3: Greece counts by its `DSD:ERR:0005`, Finland not by its `DSD:ERR:0001`, France not by its NoMatch.
    it 'counts the evidence types and the countries, and names those in service' do
      get available_evidence_path(requirement_uuid)

      text = page.at_css('main').text.squish
      expect(text).to include('5 types de justificatif référencés par 3 pays pour cette exigence.',
        'En service 4 types de justificatif, dans 2 pays : Autriche et Grèce.')
    end

    # CA2, CA3
    it 'says the Evidence Broker publishes nothing, and counts nothing' do
      get available_evidence_path(empty_requirement_uuid)

      expect(response).to have_http_status(:ok)
      expect(page.at_css('main').text.squish).to include('aucun justificatif pour cette exigence (EB:ERR:0001)')
      expect(page.css('#detail-par-pays')).to be_empty
      expect(page.css('.fr-alert')).to be_empty
    end

    it 'ends on the way to the team' do
      get available_evidence_path(requirement_uuid)

      expect(page.at_css('#titre-suite').text).to eq('Votre démarche demande ce justificatif ?')
      expect(page.css('a.fr-btn').pluck('href')).to include(ApplicationHelper::TEAM_MAIL_ADDRESS, root_path)
    end

    # CA12
    it 'hangs from the page of available evidence' do
      get available_evidence_path(requirement_uuid)

      expect(page.css('.fr-breadcrumb a').map { [it.text.squish, it['href']] }).to eq([
        ['Accueil', root_path], ['Justificatifs disponibles', available_evidence_index_path],
        ['(TEST) Test Requirement', nil],
      ])
    end

    it 'answers 404 for a requirement the copy does not hold' do
      get available_evidence_path('11111111-1111-1111-1111-111111111111')

      expect(response).to have_http_status(:not_found)
    end
  end

  # OOTS-377 CA11 and CA12: a language the copy does not carry is declared
  # nowhere, and the tab names the page, then the site.
  describe 'a requirement named in no known language' do
    before do
      answers = snapshot_answers
      key = snapshot_key({ queryId: EvidenceBrokerClient::REQUIREMENTS_QUERY })
      answers[key] = answers[key].gsub(/(<sdg:(?:Name|Description)) lang="[^"]*"/, '\\1')
      result = Directories::ProductionSweep::Result.new(answers: answers.transform_values { recorded(it) },
        own_instances: [], absences: {})
      DirectorySnapshot.record!(result, taken_at: Time.current)
    end

    it 'declares no language for its name, and no empty one anywhere' do
      get available_evidence_path(requirement_uuid)

      expect(response).to have_http_status(:ok)
      expect(page.at_css('h2#titre-exigence')['lang']).to be_nil
      expect(response.body).not_to include('lang=""')
      expect(page.at_css('title').text).to eq("#{page.at_css('h2#titre-exigence').text} - OOTS-France")
    end
  end

  # OOTS-377 RG12: a title without a language, beside one with, declares none.
  it 'declares no language for a title the directory published without one' do
    evidence_type = EvidenceType.new(id: 'type',
      descriptions: { 'FR' => 'Justificatif', nil => 'Nachweis', '' => 'Bescheinigung' })
    html = Nokogiri::HTML.fragment(ApplicationController.render(partial: 'available_evidence/titles',
      locals: { evidence_type: }))

    expect(html.to_html).not_to include('lang=""')
    expect(html.css('p').map { it.text.squish }).to eq(%w[Justificatif Nachweis Bescheinigung])
  end

  # CA5, RG5: the deployment exchanges in acceptance through a proxy; the
  # pages show the production copy all the same, and ask no directory.
  context 'when the deployment exchanges in acceptance' do
    before do
      allow(Settings).to receive_messages(common_services_environment: 'acc')
      allow(Settings).to receive(:common_services_base_url).and_return('https://mandataire.example')
      serve_production_directories
      DirectorySnapshotting::Take.call
      WebMock::RequestRegistry.instance.reset!
    end

    it 'shows the copy taken from production, and asks neither environment' do
      get available_evidence_index_path
      get available_evidence_path(requirement_uuid)

      expect(response).to have_http_status(:ok)
      expect(page.css('#detail-par-pays tbody th').size).to eq(4)
      expect(a_request(:any, directories)).not_to have_been_made
      expect(a_request(:any, /mandataire/)).not_to have_been_made
    end
  end

  # OOTS-337: Italy runs its own production instance.
  describe 'a member state read from its own instance' do
    let(:absent_italy) { { 'IT' => CommonServicesError.new('Service italien injoignable') } }
    let(:requirements_of_italy) { DirectorySnapshot::Answer.key({ queryId: EvidenceBrokerClient::REQUIREMENTS_QUERY, 'country-code': 'IT' }) }

    before do
      stub_code_list(
        countries: { 'AT' => 'Autriche (l’)', 'EL' => 'Grèce (la)', 'FI' => 'Finlande (la)', 'FR' => 'France (la)', 'IT' => 'Italie (l’)' },
        country_names: { 'AT' => 'Austria', 'EL' => 'Greece', 'FI' => 'Finland', 'FR' => 'France', 'IT' => 'Italy' },
      )
      allow(Resolv::DNS).to receive(:open).and_raise('the page resolves no record')
    end

    # Read from the last response: `page` keeps the first one of an example.
    def alerts = response.parsed_body.css('.fr-alert.fr-alert--warning.fr-alert--sm[id^="absence-"]')

    def countries_shown = response.parsed_body.css('#detail-par-pays tbody th').map { it.text.squish }

    # CA2, CA5, CA18: its types, read under `oots-cs:v1.2`, and not those the
    # deployment's instance holds on it.
    it "shows on Italy's line the types of its own instance" do
      take_snapshot(italy: true)
      get available_evidence_path(requirement_uuid)

      expect(response).to have_http_status(:ok)
      expect(page.css('#detail-par-pays tbody th').map { it.text.squish })
        .to eq(['🇦🇹 Autriche', '🇫🇮 Finlande', '🇫🇷 France', '🇬🇷 Grèce', '🇮🇹 Italie'])
      expect(rows_of('Italie').text).to include('Projectathon Evidence Type', "Agenzia per L'Italia Digitale")
      expect(page.at_css('main').text).not_to include('0a1b2c3d')
      expect(alerts).to be_empty
    end

    # CA3, CA15
    it 'lists a requirement Italy alone publishes, whose page answers' do
      take_snapshot(italy: true)
      get available_evidence_index_path

      card = page.css('#liste-exigences .fr-card').find { it.text.include?('Proof of birth of child') }
      expect(card.text).to include('Italie')
      expect(alerts).to be_empty

      get available_evidence_path(italian_only_uuid)
      expect(response).to have_http_status(:ok)
      expect(countries_shown).to eq(['🇮🇹 Italie'])
    end

    # The deployment's instance refuses by `EB:ERR:0001` a requirement Italy
    # publishes: the page shows Italy's line, not « nothing published ».
    it "shows Italy's lists for a requirement the deployment's instance holds nothing on" do
      moved = DirectorySnapshots::ITALIAN_ONLY_REQUIREMENT.sub(italian_only_uuid, empty_requirement_uuid)
      italian = italian_answers.transform_values { it.gsub(DirectorySnapshots::ITALIAN_ONLY_REQUIREMENT, moved) }
      italian[evidence_types_key(moved, country: 'IT')] =
        italian.delete(evidence_types_key(DirectorySnapshots::ITALIAN_ONLY_REQUIREMENT, country: 'IT'))
      take_snapshot(italy: true, italian:)

      get available_evidence_path(empty_requirement_uuid)

      expect(response).to have_http_status(:ok)
      expect(countries_shown).to eq(['🇮🇹 Italie'])
      expect(response.parsed_body.at_css('main').text).not_to include('EB:ERR:0001')
    end

    context 'when the copy was taken without Italy' do
      before { take_snapshot(italy: true, italian: {}, absences: absent_italy) }

      # CA12, CA13
      it 'says so to a visitor, in French and in English, without the error' do
        get available_evidence_index_path

        expect(alerts.map { it.text.squish }).to eq([
          "Italie : l'instance des annuaires de ce pays n'a pas pu être lue le 8 novembre 2026. " \
          'Ce qu\'elle publie ne figure pas sur cette page.',
        ])
        expect(page.at_css('main').text).not_to include('injoignable')

        get available_evidence_index_path(locale: 'en')
        follow_redirect!
        expect(alerts.first.text.squish).to start_with("Italy: this country's instance of the directories could not be read on")
      end

      it 'says it on the page of a requirement too' do
        get available_evidence_path(requirement_uuid)

        expect(alerts.size).to eq(1)
      end

      # CA13
      it 'tells the administrator what made the reading fail' do
        sign_in_as_administrator
        get available_evidence_index_path

        expect(alerts.first.text).to include('Service italien injoignable')
      end

      # CA14: nor what the deployment's instance holds on it.
      it 'shows no line for Italy, and counts it nowhere' do
        get available_evidence_path(requirement_uuid)

        expect(page.css('#detail-par-pays tbody th').map { it.text.squish })
          .to eq(['🇦🇹 Autriche', '🇫🇮 Finlande', '🇫🇷 France', '🇬🇷 Grèce'])
        expect(page.at_css('main').text.squish).to include('référencés par 3 pays')
      end
    end

    # CA19: Italy's Evidence Broker answered, its Data Service Directory did
    # not; what it gave is in the copy, and nothing of it is shown.
    context 'when the copy keeps what Italy answered, without Italy' do
      before { take_snapshot(italy: true, absences: absent_italy) }

      it 'names Italy on no line, no card and no choice of country' do
        get available_evidence_index_path

        expect(response.parsed_body.css('#liste-exigences [data-filter-keys]').pluck('data-filter-keys').join(' ')).not_to include('IT')
        expect(response.parsed_body.css('#filtre-pays option').pluck('value')).not_to include('IT')
        card = response.parsed_body.css('#liste-exigences .fr-card').find { it.text.include?('Proof of birth of child') }
        expect(card.text).to include('Aucun pays')

        get available_evidence_path(requirement_uuid)
        expect(countries_shown).not_to include('🇮🇹 Italie')
      end
    end

    # CA17
    context 'when Italy failed after giving its requirements' do
      before { take_snapshot(italy: true, italian: italian_answers.slice(requirements_of_italy), absences: absent_italy) }

      it 'keeps them listed, without any country, under the alert' do
        get available_evidence_index_path

        card = page.css('#liste-exigences .fr-card').find { it.text.include?('Proof of birth of child') }
        expect(card.text).to include('Aucun pays')
        expect(alerts.size).to eq(1)

        get available_evidence_path(italian_only_uuid)
        expect(response).to have_http_status(:ok)
        expect(countries_shown).to be_empty
        expect(alerts.size).to eq(1)
      end
    end

    # CA21: Austria runs no instance of its own.
    it 'sets aside a country whose record could not be resolved, and says so' do
      take_snapshot(absences: { 'AT' => CommonServicesError.new('Résolution DNS impossible') })
      get available_evidence_path(requirement_uuid)

      expect(page.css('#detail-par-pays tbody th').map { it.text.squish }).not_to include('🇦🇹 Autriche')
      expect(alerts.map { it.text.squish.split(' :').first }).to eq(['Autriche'])
    end
  end

  describe 'POST /justificatifs_disponibles/mise_a_jour' do
    # CA9
    it 'refuses a visitor without a session, and enqueues nothing' do
      expect { post available_evidence_refresh_path }.not_to have_enqueued_job(RefreshDirectorySnapshotJob)

      expect(response).to have_http_status(:forbidden)
      expect(a_request(:any, directories)).not_to have_been_made
    end

    it 'refuses an admitted agent nobody named administrator' do
      sign_in

      expect { post available_evidence_refresh_path }.not_to have_enqueued_job(RefreshDirectorySnapshotJob)
      expect(response).to have_http_status(:forbidden)
    end

    it 'launches the update for the administrator, and says so' do
      sign_in_as_administrator

      expect { post available_evidence_refresh_path }.to have_enqueued_job(RefreshDirectorySnapshotJob)
      follow_redirect!
      expect(page.at_css('.fr-alert').text.squish).to include('La mise à jour de la copie des annuaires est lancée.')
    end

    # GoodJob alone enforces the limit, so the adapter is GoodJob's for this one.
    it 'starts no second update while one is waiting or running' do
      sign_in_as_administrator
      adapter = RefreshDirectorySnapshotJob.queue_adapter
      RefreshDirectorySnapshotJob.queue_adapter = GoodJob::Adapter.new(execution_mode: :external)

      post available_evidence_refresh_path
      expect { post available_evidence_refresh_path }.not_to change(GoodJob::Job, :count).from(1)
      follow_redirect!
      expect(page.at_css('.fr-alert').text.squish).to include('Une mise à jour de la copie des annuaires est déjà en cours.')
    ensure
      RefreshDirectorySnapshotJob.queue_adapter = adapter
    end
  end
end
