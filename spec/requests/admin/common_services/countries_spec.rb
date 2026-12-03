require 'rails_helper'

# Read against the whole catalogue the Evidence Broker really answers: 53
# requirements, 687 declarations, 22 procedure codes, 27 countries.
RSpec.describe 'Admin::CommonServices::Countries' do
  before do
    sign_in
    stub_code_list
    stub_directory_resolution
    stub_directory_body('eb', 'requirements-by-procedure', *common_services_answer('eb_requirements_catalogue'))
  end

  describe 'GET /admin/common_services/countries' do
    it 'lists the jurisdictions that declared anything, and how much each declared' do
      get admin_common_services_countries_path

      expect(response.parsed_body.css('.fr-card').size).to eq(27)
      expect(response.body).to include('27 résultats')
      expect(response.parsed_body.css('input[data-controller="filter"]').first['data-filter-entries-value'])
        .to eq('#liste-pays > *')
    end

    # Read by what a reader sees rather than by the code behind it, this page
    # having nothing else to order itself on.
    it 'orders them on the name it shows' do
      get admin_common_services_countries_path

      named = response.parsed_body.css('.fr-card__title').map { |title| title.text.strip.sub(/\A\S+\s/, '') }

      expect(named).to eq(named.sort)
      expect(named).to include('Allemagne (DE)', 'Finlande (FI)', 'France (FR)')
    end

    # The two roles part here: what a country requires, and what it can prove.
    # The tally exists on the first side alone.
    it 'leads from each country to each of the two roles it holds' do
      get admin_common_services_countries_path

      expect(response.parsed_body.css("a[href='#{admin_common_services_country_procedures_path('FR')}']")).to be_present
      expect(response.parsed_body.css("a[href='#{admin_common_services_country_requirements_path('FR')}']"))
        .to be_present
    end
  end

  describe 'GET /admin/common_services/countries/:code' do
    def page = response.parsed_body

    def tile_to(path) = page.css(".fr-tile a[href='#{path}']")

    def tiles = page.css('.fr-tile').map { |tile| tile.text.squish }

    before { stub_code_list(countries: { 'AT' => 'Autriche (l’)', 'IS' => 'Islande (l’)' }) }

    it 'names the country and says its two roles, with as many procedures as it declares as a requester' do
      get admin_common_services_country_path('AT')

      expect(response).to have_http_status(:ok)
      expect(page.at_css('h1').text).to eq('🇦🇹 Autriche (AT)')
      expect(page.css('.fr-breadcrumb__link').map(&:text))
        .to eq(['Administration', 'Annuaires centraux', 'Pays', '🇦🇹 Autriche (AT)'])
      expect(tiles).to eq(['En requêteur 6 démarches déclarées',
                           'En fournisseur Les exigences pour lesquelles il publie un justificatif'])
      expect(tile_to(admin_common_services_country_procedures_path('AT')).text.strip).to eq('En requêteur')
      expect(tile_to(admin_common_services_country_requirements_path('AT')).text.strip).to eq('En fournisseur')
    end

    it 'leads nowhere on the requesting side of a country that declares no procedure' do
      get admin_common_services_country_path('IS')

      expect(response).to have_http_status(:ok)
      expect(tiles.first).to eq('En requêteur aucune démarche déclarée')
      expect(page.css('.fr-tile').first.css('a')).to be_empty
      expect(tile_to(admin_common_services_country_procedures_path('IS'))).to be_empty
      expect(tile_to(admin_common_services_country_requirements_path('IS'))).to be_present
    end

    it 'answers for a country the list does not name, by its code' do
      get admin_common_services_country_path('ZZ')

      expect(response).to have_http_status(:ok)
      expect(page.at_css('h1').text).to eq(CountryTagComponent.label('ZZ'))
    end

    it 'renders the refusal of the directory as a page' do
      stub_directory_body('eb', 'requirements-by-procedure', *common_services_answer('eb_requirements_vides'))

      get admin_common_services_country_path('AT')

      expect(response).to have_http_status(:ok)
      expect(page.css('.fr-alert').text).to include('EB:ERR:0001')
    end

    it 'answers 502 when the directory cannot be reached' do
      stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search").with(query: hash_including({})).to_timeout

      get admin_common_services_country_path('AT')

      expect(response).to have_http_status(:bad_gateway)
    end

    # The country is a link on the pages under it, and stays the page itself
    # where one descended to it from a procedure: the path walked is not rewritten.
    it 'is reached from the breadcrumb of the pages under it, and only from those' do
      code = catalogue_procedure_of('AT')
      [admin_common_services_country_requirements_path('AT'), admin_common_services_country_procedures_path('AT'),
       admin_common_services_country_procedure_path('AT', code)].each do |path|
        get path

        expect(page.css(".fr-breadcrumb a[href='#{admin_common_services_country_path('AT')}']").text)
          .to eq('🇦🇹 Autriche (AT)'), path
      end

      get admin_common_services_procedure_country_path(code, 'AT')

      expect(page.css(".fr-breadcrumb a[href='#{admin_common_services_country_path('AT')}']")).to be_empty
      expect(page.css('.fr-breadcrumb__link').last.text).to include('Autriche')
    end

    def catalogue_procedure_of(country)
      get admin_common_services_country_procedures_path(country)
      response.parsed_body.css("a[href^='/admin/common_services/countries/#{country}/procedures/']").first['href'].split('/').last
    end
  end

  describe 'GET /admin/common_services/countries/:code/requirements' do
    # The sweep costs one directory query per requirement, so the page arrives
    # without it and comes back for the listing at the address it carries. The
    # country itself is named from the start: it is what the heading says.
    it 'holds a place for the listing rather than sweeping the catalogue to render it' do
      get admin_common_services_country_requirements_path('FR')

      expect(response.parsed_body.css('h1').text).to include('Justificatifs de', 'France (FR)')
      expect(response.parsed_body.css('[data-controller="deferred"]').attr('data-deferred-url-value').value)
        .to eq(admin_common_services_country_requirements_path('FR', listing: 1))
      expect(response.body).to include('Chargement de tous les justificatifs publiés par ce pays')
      expect(a_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
        .with(query: hash_including('requirement-id'))).not_to have_been_made
    end

    # The header is what the browser reads to know the body is ours to splice
    # in, a status being unable to say it — nginx answers `502` out of its own
    # pocket when nothing runs behind it. The page itself never carries it.
    it 'stamps the listing, and only the listing, as ours to splice in' do
      stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fr')

      get admin_common_services_country_requirements_path('FR')
      expect(response.headers['Deferred-Fragment']).to be_nil

      get admin_common_services_country_requirements_path('FR', listing: 1)
      expect(response.headers['Deferred-Fragment']).to eq('1')
    end
  end

  describe 'GET /admin/common_services/countries/:code/requirements?listing=1' do
    before { stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fr') }

    # The Evidence Broker has no query that starts from a country: its own takes
    # one requirement at a time, so the page sweeps them all.
    it 'sweeps the catalogue to find what that country publishes' do
      get admin_common_services_country_requirements_path('FR', listing: 1)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.css('#exigences-satisfaites > *')).not_to be_empty
      expect(response.body).to include('FR - Test Evidence Type')
    end

    # Naming no country: the twenty-seven country pages then share the same
    # cached responses, where a `country-code` would make twenty-seven sets.
    it 'asks the directory without naming the country it narrows on' do
      get admin_common_services_country_requirements_path('FR', listing: 1)

      expect(a_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
        .with(query: hash_including('country-code' => 'FR',
          'requirement-id' => a_string_including('requirements')))).not_to have_been_made
    end

    it 'gives each card nothing between the requirement and what satisfies it' do
      get admin_common_services_country_requirements_path('FR', listing: 1)

      cards = response.parsed_body.css('#exigences-satisfaites .fr-card')
      expect(cards).not_to be_empty
      expect(cards.css('.fr-card__desc')).to be_empty
      expect(cards).to all(satisfy { |card| card.classes.include?('card--dense') })
    end

    it 'leads from each type to its providers' do
      get admin_common_services_country_requirements_path('FR', listing: 1)

      expect(response.body).to include('Voir les fournisseurs')
      expect(response.parsed_body.css('#exigences-satisfaites .entry-list--clickable')).not_to be_empty
    end

    # The French type has no OOTS data model, so the Evidence Broker publishes
    # no `StructuredEvidenceTypeDistribution` for it (chapter 3.2.4, `0..n`).
    it 'shows no format for a type the Evidence Broker publishes none for' do
      get admin_common_services_country_requirements_path('FR', listing: 1)

      expect(response.parsed_body.css('#exigences-satisfaites .entry__tag')).to be_empty
      expect(response.body).not_to include('Aucun format publié', EvidenceType::PDF)
      expect(a_request(:get, %r{/dsd/rest/search})).not_to have_been_made
    end

    it 'shows nothing for a country that publishes nothing' do
      get admin_common_services_country_requirements_path('LT', listing: 1)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.css('#exigences-satisfaites > *')).to be_empty
    end

    # This page announces what a country publishes, and counts it. A declaration
    # of non-delivery says the opposite, so it belongs to neither the listing
    # nor the tally — and the tally is read without opening a single card. The
    # declaration has its page, the requirement's.
    context 'when the country declares it issues nothing' do
      before do
        stub_directory_signature
        stub_directory_body('eb', 'evidence-types-by-requirement', evidence_types_declaring_no_match)
      end

      it 'neither lists the requirement nor counts it among those it satisfies' do
        get admin_common_services_country_requirements_path('FR', listing: 1)

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.css('#exigences-satisfaites > *')).to be_empty
        expect(response.body).not_to include('Ce pays déclare ne délivrer aucun justificatif')
        expect(response.parsed_body.css('#aucune-exigence-satisfaite').attr('hidden')).to be_nil
      end
    end

    # Only the empty result set is a result of the sweep. Any other refusal is
    # the page's, since swallowing it would drop a requirement from the listing
    # for a reason that is not "this country publishes nothing".
    context 'when the directory refuses for another reason than an empty set' do
      before do
        stub_directory_signature
        stub_directory_body('eb', 'evidence-types-by-requirement', refusing_with('EB:ERR:0002'))
      end

      it 'shows the refusal rather than a listing short of one requirement' do
        get admin_common_services_country_requirements_path('FR', listing: 1)

        expect(response.body).to include('EB:ERR:0002')
        expect(response.parsed_body.css('#exigences-satisfaites > *')).to be_empty
      end

      # The alert takes the place the listing was to fill, and nothing else: the
      # breadcrumb and the heading are already on the reader's screen.
      it 'renders the alert alone, where the page has already said where it is' do
        get admin_common_services_country_requirements_path('FR', listing: 1)

        expect(response).to have_http_status(:ok)
        expect(response.headers['Deferred-Fragment']).to eq('1')
        expect(response.parsed_body.css('h1')).to be_empty
        expect(response.parsed_body.css('.fr-breadcrumb')).to be_empty
        expect(response.parsed_body.css('.fr-alert').text).to include('EB:ERR:0002')
      end

      def refusing_with(code)
        common_services_answer('eb_requirements_vides').first.sub('EB:ERR:0001', code)
      end
    end

    # An unreachable directory is not a refusal, and the page has already
    # answered `200` without asking anyone: it is this request that carries the
    # `502`, which `deferred_controller.js` is written to inject rather than
    # replace with its own wording.
    context 'when the directory cannot be reached at all' do
      it 'answers 502 with the alert the deferred fetch will show' do
        stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search").with(query: hash_including({}))
          .to_timeout

        get admin_common_services_country_requirements_path('FR', listing: 1)

        expect(response).to have_http_status(:bad_gateway)
        expect(response.headers['Deferred-Fragment']).to eq('1')
        expect(response.body).to include('Annuaire injoignable')
      end
    end
  end

  describe 'GET /admin/common_services/countries/:code/procedures' do
    it 'lists the procedures that country declared, and what each makes it require' do
      stub_code_list(procedures: { 'V1' => 'Faire enregistrer un changement d’adresse' })

      get admin_common_services_country_procedures_path('FR')

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.css('.fr-card__title').map { |title| title.text.strip })
        .to include('V1 — Faire enregistrer un changement d’adresse')
    end

    # The same declarations, counted the same way as on the procedure's own
    # page: a country files several declarations resting on one requirement.
    it 'counts requirements, not the declarations resting on them' do
      get admin_common_services_country_procedures_path('LT')
      announced = response.parsed_body.css('.fr-card')
        .find { |card| card.css('.fr-card__title').text.strip.start_with?('T1') }

      get admin_common_services_country_procedure_path('LT', 'T1')

      expect(announced.text).to include("#{response.parsed_body.css('.fr-card').size} exigences")
    end

    it 'leads from each procedure to what that country requires under it' do
      get admin_common_services_country_procedures_path('FR')

      expect(response.parsed_body.css("a[href='#{admin_common_services_country_procedure_path('FR', 'V1')}']"))
        .to be_present
    end
  end

  # The same page is reached from a procedure too, and neither descent rewrites
  # the path the reader walked.
  describe 'GET /admin/common_services/countries/:code/procedures/:procedure_code' do
    it 'shows what that country requires, under the trail it was reached by' do
      get admin_common_services_country_procedure_path('FR', 'V1')

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.css('.fr-breadcrumb__link').map(&:text))
        .to eq(['Administration', 'Annuaires centraux', 'Pays', '🇫🇷 France (FR)', 'Démarches', 'V1'])
    end

    it 'shows the same declarations as the descent from the procedure' do
      get admin_common_services_country_procedure_path('FR', 'V1')
      from_country = response.parsed_body.css('.fr-card__title').map(&:text)

      get admin_common_services_procedure_country_path('V1', 'FR')

      expect(response.parsed_body.css('.fr-card__title').map(&:text)).to eq(from_country)
      expect(response.parsed_body.css('.fr-breadcrumb__link').map(&:text)).to include('Démarches')
    end

    it 'answers 404 for a code no member state declared' do
      get admin_common_services_country_procedure_path('FR', 'ZZ99')

      expect(response).to have_http_status(:not_found)
    end

    # `country-code` names the requester on the requirements query and the
    # provider on the evidence-types one (chapter 3.2.4): carrying the country
    # of this page into the next would silently swap its role, and hide the
    # very thing OOTS exists for — the proof comes from wherever it is held.
    it 'leads from each requirement to what satisfies it everywhere, not in this country' do
      get admin_common_services_country_procedure_path('LT', 'R1')

      expect(response.parsed_body.css("a[href^='/admin/common_services/requirements/']")).to be_present
      expect(response.parsed_body.css("a[href^='/admin/common_services/countries/LT/requirements/']")).to be_empty
    end

    it 'says which of the two roles this country holds here' do
      get admin_common_services_country_procedure_path('LT', 'R1')

      expect(response.body).to include('requêteur')
    end
  end
end
