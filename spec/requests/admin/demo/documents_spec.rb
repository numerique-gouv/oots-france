require 'rails_helper'

# The documents page of the demonstration procedure: the identity, and one
# request card per requirement, placed by the loader as a service provider's
# portal places it (OOTS-395).
RSpec.describe 'Admin::Demo::Documents' do
  # The one requirement `eb_requirements_fr` holds, and the two of
  # `eb_requirements_t1_fr`, which is the procedure of the demonstration.
  let(:requirement) { '00000000-0000-0000-0000-000000000000' }
  let(:first_requirement) { 'ffffffff-ffff-ffff-ffff-ffffffffffff' }
  let(:second_requirement) { '2d21a531-d30e-4e30-9e5e-b53d6aedb30b' }

  before do
    sign_in
    identify_demo_user
    stub_code_list
    stub_directory_resolution
    stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_fr')
  end

  describe 'GET /admin/demo/documents' do
    # CA5: the page declares its language once, on `<html>`; only what a
    # directory published — a value, the name of a requirement to add — carries a `lang`.
    it 'marks no sentence of its own with a language, in French as in English' do
      ['', 'en'].each do |language|
        get admin_demo_documents_path(version: 'v2.0', procedure: 'T1', locale: language.presence)
        follow_redirect! if response.redirect?

        page = response.parsed_body
        expect(page.at_css('html')['lang']).to eq(language.presence || 'fr')
        expect(page.css('main [lang]').reject { it.matches?('.directory-value, .entry__name, oots-request-card') }).to be_empty
      end
    end

    it 'asks the contract nothing: nothing is opened by looking at the page' do
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      expect(a_request(:post, "#{Settings.oots_france_url}/api/v1/evidence_requests")).not_to have_been_made
    end

    # The resolution walks the chain a request walks: the procedure is asked at
    # home, the evidence types in the country the evidence is sought in — the
    # deployment's own until the user picks another.
    it 'asks about the study financing procedure in France' do
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      expect(a_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
        .with(query: hash_including('procedure-id' => 'T1', 'country-code' => 'FR'))).to have_been_made
    end

    # Chapter 2.2 §2 makes the portal answerable for the identity in the request
    # matching the one the eID means yielded, so the page shows it and offers no
    # field on it.
    it 'shows the identity the authentication attested, and offers no field on it' do
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      card = response.parsed_body.at_css('main .identity-card')
      rows = card.css('dl > div').to_h { |pair| [pair.at_css('dt').text.squish, pair.at_css('dd').text.squish] }

      expect(rows).to include('Nom' => 'Sørensen', 'Prénom(s)' => 'Freja Marie')
      expect(card.css('.identity-card__level').text.squish).to eq('Niveau de garantie : Substantial')
      expect(card.css('input:not([type=hidden]), select, textarea')).to be_empty
    end

    # OOTS-296 CA1: the button that ends the FranceConnect+ session alone,
    # named apart from the « Se déconnecter » of the header.
    it 'offers to sign out of FranceConnect+ from the identity card, in French as in English' do
      { '' => 'Se déconnecter de FranceConnect+', 'en' => 'Sign out of FranceConnect+' }.each do |language, label|
        get admin_demo_documents_path(version: 'v2.0', procedure: 'T1', locale: language.presence)
        follow_redirect! if response.redirect?

        button = response.parsed_body.at_css('main .identity-card .identity-card__action button')
        expect(button.text.squish).to eq(label)
        expect(button['title']).to eq(label)
        expect(button['class']).to include('fr-btn--sm', 'fr-btn--tertiary', 'fr-icon-logout-box-r-line')
        expect(button['class']).not_to include('fr-btn--icon-')
        expect(button.ancestors('form').first['action']).to eq(admin_demo_identification_path(version: 'v2.0', procedure: 'T1'))
      end
    end

    it 'shows the eIDAS identifier in grey on the line of the level, when the authentication yielded one' do
      identify_demo_user(userinfo: FranceConnectStubs::DANISH_USERINFO.merge('person_identifier' => 'DK/FR/123456'))
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      line = response.parsed_body.at_css('main .identity-card .identity-card__level .identity-card__eidas')
      expect(line['class']).to include('fr-text-mention--grey')
      expect(line.text.squish).to eq('Identifiant eIDAS : DK/FR/123456')
      expect(line.at_css('.fr-sr-only').text).to eq('Identifiant eIDAS :')
    end

    it 'shows no eIDAS identifier when the authentication yielded none' do
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      expect(response.parsed_body.at_css('main .identity-card__eidas')).to be_nil
    end

    # CA10: the demonstration is the same from either card — the same identity
    # shown, the same requirements, the same request zones. Which FranceConnect+
    # attested is held in the session and said nowhere on this page.
    it 'shows the same page whichever FranceConnect+ attested the identity' do
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
      by_the_fake = response.parsed_body.at_css('main').text.squish

      identify_demo_user(instance: real_france_connect)
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      expect(response.parsed_body.at_css('main').text.squish).to eq(by_the_fake)
    end

    # The `sub` is a pseudonym of FranceConnect+'s own, per service provider:
    # showing it beside a missing eIDAS identifier would invite taking it for
    # one.
    it 'never shows the pseudonym FranceConnect+ handed this service provider' do
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      expect(response.body).not_to include(FranceConnectStubs::DANISH_USERINFO.fetch('sub'))
    end

    # A directory that refuses carries a code and raises nothing: the page keeps
    # its section and says what is known — nothing was listed — rather than
    # standing under a heading followed by nothing.
    it 'says that nothing was listed when the Evidence Broker refuses' do
      stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_empty')

      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      expect(response).to have_http_status(:ok)
      expect(cards).to be_empty
      expect(response.parsed_body.css('main').text).to include("n'ont listé aucun justificatif pour cette démarche")
    end

    # Une panne d'annuaire n'est pas un refus : elle ne porte aucun code, et
    # `DirectoryLookup::Refusing` la relève. Le contrôleur la rend comme les
    # pages d'annuaire voisines, et l'exigence 27 interdit alors d'offrir de
    # confirmer quoi que ce soit.
    it 'says so, and offers nothing to confirm, when the directories cannot be reached' do
      stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search").with(query: hash_including({})).to_timeout

      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      expect(response).to have_http_status(:bad_gateway)
      expect(response.parsed_body.css('main').text).to include("Les annuaires européens n'ont pas pu être joints")
      expect(cards).to be_empty
    end

    %w[demo_identity demo_id_token].each do |kept_alone|
      it "sends back to the start a browser that kept #{kept_alone} alone" do
        cookies.delete((%w[demo_identity demo_id_token] - [kept_alone]).sole)

        get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

        expect(response).to redirect_to(admin_demo_root_path)
      end
    end

    it 'sends an operator holding no identity back to the start' do
      reset_session_identity

      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      expect(response).to redirect_to(admin_demo_root_path)
    end

    # The other half of the same condition, and the one an identity alone would
    # hide: the journey names the conversation every request of this walk goes
    # out under, and says which requests the page may report on. A session
    # holding one without the other was written under a shape this code no
    # longer reads.
    it 'sends an operator holding no journey back to the start, identity or no identity' do
      allow(Demo::Journey).to receive(:from_session).and_return(nil)

      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      expect(response).to redirect_to(admin_demo_root_path)
    end
  end

  # The line the journey plays, chosen before the identification: the pages
  # of the walk live under it, and a provider whose gateway does not announce it
  # offers no button.
  describe 'the line of the journey' do
    # One crumb per segment of the address.
    it 'hangs its trail on the segments of its address' do
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      expect(response.parsed_body.css('.fr-breadcrumb__link').map { |crumb| crumb.text.squish })
        .to eq(['Administration', 'Démo', '2.0', 'Démarche T1', 'Vos justificatifs'])
    end

    # CA3 of OOTS-253: a journey plays one procedure as it plays one line.
    it 'sends a page of another procedure back to the screen the line is chosen on' do
      identify_demo_user(version: 'v1.2', procedure: '00')

      get admin_demo_documents_path(version: 'v1.2', procedure: '00')
      expect(response).to have_http_status(:ok)

      get admin_demo_documents_path(version: 'v1.2', procedure: 'T1')
      expect(response).to redirect_to(admin_demo_root_path)

      get admin_demo_documents_path(version: 'v2.0', procedure: '00')
      expect(response).to redirect_to(admin_demo_root_path)
    end

    it 'sends a page of the other line back to the screen the line is chosen on' do
      identify_demo_user(version: 'v1.2')

      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
      expect(response).to redirect_to(admin_demo_root_path)

      post admin_demo_card_token_path(requirement:, version: 'v2.0', procedure: 'T1'), as: :json, params: {}
      expect(response).to have_http_status(:unauthorized)
    end

    # OOTS-395 RG3: the card asks in the line of the journey.
    it 'has every card ask in the line of the journey' do
      identify_demo_user(version: 'v1.2')

      get admin_demo_documents_path(version: 'v1.2', procedure: 'T1')

      expect(cards.pluck('specification')).to eq(['oots-edm:v1.2'])
    end
  end

  # OOTS-395 CA1 and CA2: the cards, as a portal places them.
  describe 'the request cards' do
    before { stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_t1_fr') }

    it 'places one card per requirement the procedure rests on, in its order' do
      get documents_path

      expect(cards.map { |card| card.parent['id'] }).to eq(["exigence-#{first_requirement}", "exigence-#{second_requirement}"])
      expect(cards.first.attributes.transform_values(&:value)).to eq(
        'procedure' => 'T1', 'requirement' => requirement_uri(first_requirement), 'lang' => 'fr',
        'specification' => 'oots-edm:v2.0', 'token-route' => admin_demo_card_token_path(requirement: first_requirement, version: 'v2.0', procedure: 'T1'),
      )
    end

    it 'names its language in the language the page is read in' do
      get documents_path(locale: 'en')
      follow_redirect!

      expect(cards.pluck('lang')).to eq(%w[en en])
    end

    # RG2: the loader and its stylesheet from the card's origin, pinned by
    # their digests, and the policy of the page opening that origin to the
    # three directives a portal opens to it.
    it 'links the loader from the origin of the card, pinned by its digests' do
      get documents_path

      origin = Demo::CardOrigin.url
      script = response.parsed_body.at_css("head script[src^='#{origin}']")
      sheet = response.parsed_body.at_css("head link[rel=stylesheet][href^='#{origin}']")
      expect(script['src']).to eq("#{origin}/card/v1.1.0/loader.js")
      expect(script['integrity']).to eq(Card::LoaderEndpoint.integrity('v1.1.0'))
      expect(sheet['integrity']).to eq(Card::LoaderEndpoint.integrity('v1.1.0', 'css'))
      expect([script, sheet].pluck('crossorigin')).to eq(%w[anonymous anonymous])

      policy = response.headers['Content-Security-Policy']
      %w[script-src style-src frame-src].each do |directive|
        expect(policy[/#{directive} [^;]*/]).to include(origin)
      end
    end

    # CA16: a card resumes on the exchanges it opened in this journey, and on
    # no other.
    it 'hands each card the exchanges it opened in this journey, in their order' do
      registered_request('premier', journey_id:, requirement_uuid: first_requirement)
      registered_request('ailleurs', journey_id: 'un-autre-parcours', requirement_uuid: first_requirement)
      registered_request('second', journey_id:, requirement_uuid: first_requirement)

      get documents_path

      expect(cards.pluck('exchange')).to eq(['premier second', nil])
    end

    # A new identification opens a journey: its cards start again.
    it 'resumes on nothing once the user has identified anew' do
      get documents_path
      registered_request('premier', journey_id:, requirement_uuid: first_requirement)

      identify_demo_user

      get documents_path
      expect(cards.pluck('exchange')).to eq([nil, nil])
    end
  end

  # The identity is the operator's, and `Demo::UserIdentity.from_cookie` answers
  # `nil` to anything it can no longer read.
  def reset_session_identity
    allow(Demo::UserIdentity).to receive(:from_cookie).and_return(nil)
  end

  def documents_path(**) = admin_demo_documents_path(version: 'v2.0', procedure: 'T1', **)

  def cards = response.parsed_body.css('main oots-request-card')

  def journey_id = Demo::Journey.from_session(session[:demo_journey]).id
end
