require 'rails_helper'

# The simulated Belgian portal of the public demonstration (OOTS-409): the
# pages of the example procedure under an entrance, a registration, a layout
# and a form of their own. What both portals do alike is proven on the
# delivered one, in `example_spec.rb`; here, what differs and what must stay
# apart.
RSpec.describe 'The simulated Belgian portal' do
  def page = response.parsed_body

  def entrance = Demo::Entrance::BELGIAN_EXAMPLE

  def identify_visitor(**) = identify_demo_user(entrance:, userinfo: FRENCH_USERINFO, **)

  def journey = Demo::Journey.from_session(session[entrance.journey_key])

  def reference = Demo::Request.reference(journey_id: journey.id, requirement_uuid: requirement)

  def requirement = Demonstration::Example::BaseController::REQUIREMENT_UUID

  FRENCH_USERINFO = FranceConnectStubs::DANISH_USERINFO.merge(
    'given_name' => 'Camille', 'family_name' => 'MARTIN', 'birthdate' => '1991-07-04',
  ).freeze

  let(:exchange) { 'aaaaaaaa-0000-4000-8000-000000000409' }

  let(:complete) do
    { profession: 'speech_therapist', street: '1 rue de la Loi', postal_code: '1000', city: 'Bruxelles' }
  end

  def submit(fields = {}, oots_exchange: nil)
    post demonstration_belgian_example_application_path,
      params: { belgian_example_application_form: complete.merge(fields), oots_exchange: }.compact
  end

  before do
    declare_france_connect(fake_france_connect)
    stub_code_list
  end

  # CA2.
  it 'does not exist where no FranceConnect+ is declared' do
    allow(Settings).to receive(:france_connect_instances).and_return([])

    get '/demonstration/diplome-francais'
    expect(response).to have_http_status(:not_found)
    get '/demonstration/diplome-francais/formulaire'
    expect(response).to have_http_status(:not_found)
    post '/demonstration/diplome-francais/card/token'
    expect(response).to have_http_status(:not_found)
  end

  describe 'the home page' do
    # CA3, CA4, CA5.
    it 'has a header of its own, no block of the French State, and a button per FranceConnect+' do
      declare_france_connect(real_france_connect)

      get '/demonstration/diplome-francais'

      expect(response).to have_http_status(:ok)
      expect(seen(page.at_css('.belgian-portal__name'))).to eq('Administration belge de démonstration (OOTS-France)')
      expect(page.css('.belgian-portal__languages a').map { [seen(it), it['href'], it['aria-current']] }).to eq([
        ['FR', '/demonstration/diplome-francais?locale=fr', 'true'],
        ['EN', '/demonstration/diplome-francais?locale=en', nil],
      ])
      expect(page.at_css('.fr-header, .fr-logo')).to be_nil
      expect(page.text).not_to include('République')
      expect(seen(page.at_css('.belgian-portal__banner p'))).to eq(
        "Démonstration — données fictives. Portail belge simulé : la demande part d'OOTS-France.",
      )
      banner_link = page.at_css('.belgian-portal__banner a')
      expect([seen(banner_link), banner_link['href']]).to eq(['Revenir sur OOTS-France', '/demonstration'])
      expect(seen(page.at_css('h1'))).to eq("Faire reconnaître un diplôme paramédical obtenu dans l'Union européenne")
      expect(seen(page.at_css('main'))).to include('Faire reconnaître en Belgique un diplôme paramédical',
        'Diplôme, certificat ou titre de formation obtenu')
      expect(page.css('main li').map { seen(it) }).to include('Diplôme, certificat ou titre de formation obtenu')
      expect(page.text.downcase).not_to include('traduction')
      expect(page.css('form[action="/demonstration/diplome-francais/identification"] button').size).to eq(2)
      expect(seen(page.at_css('footer'))).to include('portail simulé par OOTS-France')
      expect(page.at_css('footer a')['href']).to eq('/demonstration')
    end

    # CA4: the font is the deployment's own, and nothing is linked elsewhere.
    it 'links no stylesheet, script or icon of another site' do
      get '/demonstration/diplome-francais'

      addresses = page.css('link[href], script[src]').map { it['href'] || it['src'] }
      expect(addresses.map { URI.join(request.url, it).host }.uniq).to eq([request.host])
      expect(response.headers['Content-Security-Policy']).to include("font-src 'self'")
    end

    # CA18.
    it 'reads in English to a reader who chose English' do
      cookies[:locale] = 'en'

      get '/demonstration/diplome-francais'

      expect(seen(page.at_css('h1'))).to eq('Have a paramedical diploma obtained in the European Union recognised')
      expect(seen(page.at_css('.belgian-portal__name'))).to eq('Belgian demonstration administration (OOTS-France)')
      expect(seen(page.at_css('.belgian-portal__banner'))).to start_with('Demonstration — fictitious data.')
    end
  end

  describe 'the identification' do
    # CA6.
    it 'sends a visitor who is not identified back to the home page of this portal' do
      get demonstration_belgian_example_application_path
      expect(response).to redirect_to('/demonstration/diplome-francais')

      get demonstration_belgian_example_submitted_application_path
      expect(response).to redirect_to('/demonstration/diplome-francais')
    end

    it 'sends a departure for an unknown FranceConnect+ back to the home page of this portal' do
      post demonstration_belgian_example_identification_path, params: { france_connect: 'inconnu' }

      expect(response).to redirect_to('/demonstration/diplome-francais')
    end

    it 'brings an identified visitor to the form of this portal, the journey playing AM1' do
      identify_visitor

      expect(response).to redirect_to('/demonstration/diplome-francais/formulaire')
      expect(journey).to have_attributes(procedure_code: 'AM1')
      expect(held_demo_identity(entrance)).to include(family_name: 'MARTIN')
    end

    # CA15.
    it 'keeps the visitor apart from the delivered portal, and signs out back to this one' do
      identify_visitor

      get demonstration_example_application_path
      expect(response).to redirect_to(demonstration_example_root_path)
      expect(held_demo_identity(Demo::Entrance::EXAMPLE)).to be_nil

      delete demonstration_belgian_example_identification_path
      expect(held_demo_identity(entrance)).to be_nil
      expect(session[:france_connect_logout_home]).to eq('/demonstration/diplome-francais')
    end
  end

  describe 'the form' do
    before { identify_visitor }

    def card = Nokogiri::HTML.fragment(page.at_css('template').inner_html).at_css('oots-request-card')

    # CA6, CA8, CA9, CA10.
    it 'shows the sections of the delivered portal, the Belgian professions and no country' do
      get demonstration_belgian_example_application_path

      expect(page.css('form legend h2').map { seen(it) }).to eq(['Votre identité', 'Votre demande',
                                                                 'Votre adresse en Belgique', 'Votre diplôme'])
      expect(seen(page.at_css('.identity-card'))).to include('MARTIN', 'Camille')
      professions = page.css('#belgian_example_application_form_profession option').reject { it['value'].blank? }
      expect(professions.map { seen(it) }).to eq(['Infirmier responsable de soins généraux', 'Kinésithérapeute',
                                                  'Logopède', 'Ergothérapeute', 'Diététicien', 'Podologue', 'Audiologue',
                                                  'Technologue de laboratoire médical'])
      expect(page.css('option[selected]')).to be_empty
      expect(page.css('[name*="country"]')).to be_empty
      expect(seen(page.at_css('.fr-callout'))).to end_with("via OOTS, le système européen d'échange de justificatifs.")
      expect(page.text).not_to include('laissez la France')
      expect(page.text.downcase).not_to include('traduction')
    end

    # CA11.
    it 'keeps the card of a portal in its template, under the token route of this portal' do
      get demonstration_belgian_example_application_path

      expect(card.to_h).to include('procedure' => 'AM1', 'token-route' => '/demonstration/diplome-francais/card/token',
        'requirement' => "https://sr.acc.oots.tech.ec.europa.eu/requirements/#{requirement}")
      expect(card.to_h.keys).not_to include('specification', 'requirement-outside-procedure', 'country', 'exchange')
      expect(page.at_css('script[crossorigin][integrity]')).to be_present
    end

    # CA15: what the browser keeps for the way back is kept apart from the delivered portal's.
    it 'keeps what was typed under a key of its own' do
      get demonstration_belgian_example_application_path

      expect(page.at_css('form[data-controller="example-application"]')['data-example-application-storage-key-value'])
        .to eq('oots-belgian_example-application')
    end

    # CA7 on the server's side.
    it 'comes back from the preview space with retrieving chosen and the card on its exchange' do
      get demonstration_belgian_example_application_path, params: { oots_exchange: exchange }

      expect(page.at_css('#belgian_example_application_form_diploma_source_retrieve')['checked']).to be_present
      expect(page.at_css('[data-example-application-target="slot"] oots-request-card')['exchange']).to eq(exchange)
    end

    # CA9.
    it 'wants a Belgian postal code of four digits' do
      submit({ postal_code: '75001', diploma_source: 'upload', diploma_file: 'diplome.pdf' })

      expect(response).to have_http_status(:unprocessable_content)
      expect(seen(page.at_css('#postal_code-messages'))).to eq('Saisissez un code postal à quatre chiffres.')
      expect(page.at_css('#belgian_example_application_form_street')['value']).to eq('1 rue de la Loi')
    end

    it 'refuses a profession of the delivered portal' do
      submit({ profession: 'orthoptist', diploma_source: 'upload', diploma_file: 'diplome.pdf' })

      expect(response).to have_http_status(:unprocessable_content)
      expect(seen(page.at_css('#profession-messages'))).to eq('Choisissez une profession de la liste.')
    end

    # CA7.
    it 'refuses a diploma to retrieve when no exchange was delivered' do
      stub_exchange_state(exchange, reference:, status: 'preview_required')

      submit({ diploma_source: 'retrieve' }, oots_exchange: exchange)

      expect(response).to have_http_status(:unprocessable_content)
      expect(seen(page.at_css('#diplome-messages'))).to eq(
        "Votre diplôme n'a pas encore été récupéré. Demandez-le sur la carte, ou déposez-le vous-même.",
      )
    end

    # CA12, CA21: the state read in the process, under the SIRET of this portal.
    it 'submits an application whose diploma was delivered, shows its summary, and sends a reload back' do
      stub_exchange_state(exchange, reference:, status: 'delivered')

      submit({ diploma_source: 'retrieve' }, oots_exchange: exchange)
      follow_redirect!

      expect(response).to have_http_status(:ok)
      expect(seen(page.at_css('h1'))).to eq("Faire reconnaître un diplôme paramédical obtenu dans l'Union européenne")
      expect(seen(page.at_css('.fr-alert--success'))).to include('Votre dossier a été déposé')
      summary = seen(page.at_css('dl.example-summary'))
      expect(summary).to include('Camille MARTIN', '4 juillet 1991', 'Logopède', '1 rue de la Loi, 1000 Bruxelles',
        'Récupéré via OOTS', exchange)
      expect(summary).not_to include('Belgique')
      expect(state_read_under('00000000000010', exchange)).to have_been_made.at_least_once
      expect(page.at_css('dl.example-summary a.fr-link')['href'])
        .to eq("/demonstration/diplome-francais/dossier-depose/diplome/#{exchange}")

      get demonstration_belgian_example_submitted_application_path
      expect(response).to redirect_to('/demonstration/diplome-francais/formulaire')
    end

    # CA18.
    it 'reads in English to a reader who chose English' do
      cookies[:locale] = 'en'

      get demonstration_belgian_example_application_path

      expect(seen(page.at_css('label[for="belgian_example_application_form_profession"]')))
        .to eq('Profession you wish to practise *')
      expect(page.css('form legend h2').map { seen(it) }).to include('Your address in Belgium')
    end
  end

  # CA12.
  describe 'the retrieved diploma' do
    let(:document_path) { "#{Settings.oots_france_url}/api/v1/evidence_requests/#{exchange}/document" }

    before do
      identify_visitor
      stub_request(:get, document_path)
        .to_return(status: 200, body: '%PDF-1.7 diplome', headers: { 'Content-Type' => 'application/pdf' })
    end

    it 'opens the evidence under a call token of this portal' do
      stub_exchange_state(exchange, reference:, status: 'delivered')

      get demonstration_belgian_example_retrieved_diploma_path(exchange:)

      expect(response.body).to eq('%PDF-1.7 diplome')
      expect(a_request(:get, document_path).with do |request|
        JWT.decode(request.headers['Authorization'].delete_prefix('Bearer '), nil, false).first['iss'] == '00000000000010'
      end).to have_been_made.once
    end

    it "refuses another visitor's exchange" do
      stub_exchange_state(exchange, status: 'delivered',
        reference: Demo::Request.reference(journey_id: 'un-autre', requirement_uuid: requirement))

      get demonstration_belgian_example_retrieved_diploma_path(exchange:)

      expect(response).to have_http_status(:not_found)
    end
  end

  # CA14.
  describe 'the token route' do
    before do
      identify_visitor
      stub_oots_france_public_keys
    end

    def ask(body = {})
      post demonstration_belgian_example_card_token_path, params: body.to_json,
        headers: { 'Content-Type' => 'application/json' }
    end

    def token = response.parsed_body['token']

    it 'seals a beneficiary token under the SIRET of this portal' do
      ask

      claims = JWT.decode(JWE.decrypt(token, oots_france_key), nil, false).first
      expect(claims).to include('iss' => '00000000000010', 'reference' => reference)
    end

    it 'seals a call token for an exchange of this visitor, and refuses another one' do
      stub_exchange_state(exchange, reference:)
      ask({ exchange: })
      expect(JWT.decode(token, nil, false).first).to include('iss' => '00000000000010', 'exchange' => exchange)

      other = 'aaaaaaaa-0000-4000-8000-000000000043'
      stub_exchange_state(other, reference: Demo::Request.reference(journey_id: 'un-autre', requirement_uuid: requirement))
      ask({ exchange: other })
      expect(response).to have_http_status(:forbidden)
    end

    it 'answers 401 without an identification' do
      reset!
      declare_france_connect(fake_france_connect)

      ask

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
