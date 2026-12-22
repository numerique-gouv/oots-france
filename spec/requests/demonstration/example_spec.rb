require 'rails_helper'

# The example procedure of the public demonstration (OOTS-408): the portal of a
# fictitious DREETS, a client of the requester contract under a registration of
# its own.
RSpec.describe 'The example procedure' do
  def page = response.parsed_body

  def entrance = Demo::Entrance::EXAMPLE

  def identify_visitor(**) = identify_demo_user(entrance:, **)

  def journey = Demo::Journey.from_session(session[entrance.journey_key])

  def reference = Demo::Request.reference(journey_id: journey.id, requirement_uuid: requirement)

  def requirement = Demonstration::Example::BaseController::REQUIREMENT_UUID

  def card = page.at_css('oots-request-card')

  let(:exchange) { 'aaaaaaaa-0000-4000-8000-000000000042' }

  let(:complete) do
    { profession: 'nurse', street: '20 avenue de Ségur', postal_code: '75007', city: 'Paris' }
  end

  def submit(fields = {}, oots_exchange: nil)
    post demonstration_example_application_path,
      params: { example_application_form: complete.merge(fields), oots_exchange: }.compact
  end

  before do
    declare_france_connect(fake_france_connect)
    stub_code_list
  end

  # CA3.
  it 'does not exist where no FranceConnect+ is declared' do
    allow(Settings).to receive(:france_connect_instances).and_return([])

    get '/demonstration/diplome-etranger'
    expect(response).to have_http_status(:not_found)
    get '/demonstration/diplome-etranger/formulaire'
    expect(response).to have_http_status(:not_found)
    post '/demonstration/diplome-etranger/card/token'
    expect(response).to have_http_status(:not_found)
  end

  describe 'the home page' do
    # CA4, CA5.
    it 'has a header of its own, the banner and a button per FranceConnect+' do
      declare_france_connect(real_france_connect)

      get demonstration_example_root_path

      expect(response).to have_http_status(:ok)
      expect(seen(page.at_css('.fr-header__service-title'))).to eq('DREETS de démonstration (OOTS-France)')
      links = page.css('header a').reject { it.ancestors('.fr-translate').any? }
      expect(links.pluck('href')).to eq(['/demonstration/diplome-etranger'])
      expect(page.at_css('.fr-translate')).to be_present
      expect(seen(page.at_css('.fr-notice__title'))).to eq('Démonstration — données fictives')
      expect([seen(page.at_css('.fr-notice__link')), page.at_css('.fr-notice__link')['href']])
        .to eq(['Revenir sur OOTS-France', '/demonstration'])
      expect(seen(page.at_css('h1'))).to eq('Demande de reconnaissance des qualifications professionnelles')
      expect(page.css('h2').map { seen(it) }).to include("Quel est l'objet de la démarche ?",
        'Quelles sont les pièces justificatives à fournir ?', 'Commencer la démarche')
      expect(page.css('form[action="/demonstration/diplome-etranger/identification"] button').size).to eq(2)
      expect(page.at_css('footer a.fr-footer__bottom-link')['href']).to eq('/demonstration')
    end

    # CA24.
    it 'reads in English to a reader who chose English' do
      cookies[:locale] = 'en'

      get demonstration_example_root_path

      expect(seen(page.at_css('h1'))).to eq('Application for the recognition of professional qualifications')
      expect(seen(page.at_css('.fr-header__service-title'))).to eq('Demonstration DREETS (OOTS-France)')
    end
  end

  describe 'the identification' do
    # CA6.
    it 'sends a visitor who is not identified back to the home page' do
      get demonstration_example_application_path
      expect(response).to redirect_to(demonstration_example_root_path)

      get demonstration_example_submitted_application_path
      expect(response).to redirect_to(demonstration_example_root_path)

      get demonstration_example_retrieved_diploma_path(exchange:)
      expect(response).to redirect_to(demonstration_example_root_path)
    end

    it 'brings an identified visitor to the form, the journey playing AM1 in the line France prefers' do
      identify_visitor

      expect(response).to redirect_to(demonstration_example_application_path)
      expect(journey).to have_attributes(procedure_code: 'AM1', specification: EdmSpecification.preferred)
      expect(held_demo_identity(entrance)).to include(family_name: 'Sørensen')
    end

    # CA7.
    it 'keeps the visitor apart from the walk of the demonstration procedure' do
      identify_visitor

      get demonstration_documents_path(version: 'v2.0', procedure: 'T1')

      expect(response).to redirect_to('/demonstration')
      expect(held_demo_identity(Demo::Entrance::PUBLIC)).to be_nil
    end

    it 'sends an identified visitor from the home page on to the form' do
      identify_visitor

      get demonstration_example_root_path

      expect(response).to redirect_to(demonstration_example_application_path)
    end

    it 'signs out back to the home page of the procedure' do
      identify_visitor

      delete demonstration_example_identification_path

      expect(held_demo_identity(entrance)).to be_nil
      expect(session[:france_connect_logout_home]).to eq(demonstration_example_root_path)
    end
  end

  describe 'the form' do
    before { identify_visitor }

    # CA8, CA9, CA10.
    it 'shows its sections in order, the identity without a field, and no choice made' do
      get demonstration_example_application_path

      expect(page.css('form legend h2').map { seen(it) }).to eq(['Votre identité', 'Votre demande', 'Votre adresse en France',
                                                                 'Votre diplôme'])
      expect(seen(page.at_css('.identity-card'))).to include('Sørensen', 'Freja Marie')
      card_classes = page.at_css('.identity-card')['class'].split
      expect(card_classes).to include('fr-col-12')
      expect(card_classes).not_to include('fr-col-md-8')
      expect(page.css('input[name*="family_name"], input[name*="given_name"]')).to be_empty

      professions = page.css('#example_application_form_profession option').reject { it['value'].blank? }
      expect(professions.size).to eq(13)
      expect(page.at_css('#example_application_form_country')).to be_nil
      expect(page.css('option[selected]')).to be_empty
      expect(page.css('input[type=radio][checked]')).to be_empty
    end

    it 'explains OOTS before the question' do
      get demonstration_example_application_path

      diploma = page.css('form > fieldset')[3]
      text = seen(diploma)
      expect(text.index('via OOTS')).to be < text.index('Comment souhaitez-vous fournir votre diplôme ?')
    end

    # CA12, CA13: the card waits in a template, the form is not multipart.
    it 'keeps the card in a template until retrieving is chosen, with the attributes of a portal' do
      get demonstration_example_application_path

      expect(page.at_css('[data-example-application-target="slot"] oots-request-card')).to be_nil
      template = Nokogiri::HTML.fragment(page.at_css('template').inner_html).at_css('oots-request-card')
      expect(template.to_h).to include('procedure' => 'AM1', 'token-route' => '/demonstration/diplome-etranger/card/token',
        'requirement' => "https://sr.acc.oots.tech.ec.europa.eu/requirements/#{requirement}", 'country' => 'BE')
      expect(template.to_h.keys).not_to include('specification', 'requirement-outside-procedure', 'exchange')
      expect(page.at_css('script[crossorigin][integrity]')).to be_present
      expect(page.at_css('form[action="/demonstration/diplome-etranger/formulaire"]')['enctype']).to be_nil
    end

    # CA14 on the server's side.
    it 'comes back from the preview space with retrieving chosen and the card on its exchange' do
      get demonstration_example_application_path, params: { oots_exchange: exchange }

      expect(page.at_css('#example_application_form_diploma_source_retrieve')['checked']).to be_present
      expect(page.at_css('[data-example-application-target="slot"] oots-request-card')['exchange']).to eq(exchange)
    end

    # CA15.
    it 'shows the form again with what was typed and an error under the missing profession' do
      submit({ profession: '', diploma_source: 'upload', diploma_file: 'diplome.pdf' })

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at_css('.fr-select-group--error #example_application_form_profession')).to be_present
      expect(seen(page.at_css('#profession-messages'))).to eq('Choisissez la profession que vous souhaitez exercer.')
      expect(page.at_css('#example_application_form_street')['value']).to eq('20 avenue de Ségur')
    end

    it 'bounds what travels in the flash, and wants a French postal code' do
      submit({ street: '😀' * 101, postal_code: '1000', diploma_source: 'upload', diploma_file: 'diplome.pdf' })

      expect(response).to have_http_status(:unprocessable_content)
      expect(seen(page.at_css('#street-messages'))).to eq('Votre adresse ne doit pas dépasser 100 caractères.')
      expect(seen(page.at_css('#postal_code-messages'))).to eq('Saisissez un code postal à cinq chiffres.')
    end

    it 'writes neither the address nor the file name in the log' do
      filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
      form = { 'profession' => 'nurse', 'street' => 'a', 'postal_code' => '75007', 'city' => 'b', 'diploma_file' => 'c' }

      expect(filter.filter('example_application_form' => form)['example_application_form']).to eq(
        'profession' => 'nurse', 'street' => '[FILTERED]', 'postal_code' => '[FILTERED]', 'city' => '[FILTERED]',
        'diploma_file' => '[FILTERED]',
      )
    end

    it 'wants a file when the visitor chose to upload their diploma' do
      submit({ diploma_source: 'upload', diploma_file: '' })

      expect(response).to have_http_status(:unprocessable_content)
      expect(seen(page.at_css('#diplome-messages'))).to eq('Déposez votre diplôme.')
    end

    it 'asks the visitor to come back when the contract cannot be read, rather than blaming their answer' do
      stub_exchange_state(exchange, http_status: 503, error: 'panne')

      submit({ diploma_source: 'retrieve' }, oots_exchange: exchange)

      expect(response).to have_http_status(:unprocessable_content)
      expect(seen(page.at_css('#diplome-messages'))).to eq(
        'Nous ne pouvons pas vérifier la récupération de votre diplôme pour le moment. Réessayez dans quelques minutes.',
      )
    end

    it 'refuses a diploma to retrieve when no exchange was delivered' do
      stub_exchange_state(exchange, reference:, status: 'preview_required')

      submit({ diploma_source: 'retrieve' }, oots_exchange: exchange)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at_css('fieldset.fr-fieldset--error')).to be_present
      expect(seen(page.at_css('#diplome-messages'))).to eq(
        "Votre diplôme n'a pas encore été récupéré. Demandez-le sur la carte, ou déposez-le vous-même.",
      )
      expect(page.at_css('[data-example-application-target="slot"] oots-request-card')['exchange']).to eq(exchange)
    end

    # CA21.
    it 'refuses an exchange whose state names another visitor' do
      stub_exchange_state(exchange, status: 'delivered',
        reference: Demo::Request.reference(journey_id: 'un-autre', requirement_uuid: requirement))

      submit({ diploma_source: 'retrieve' }, oots_exchange: exchange)

      expect(response).to have_http_status(:unprocessable_content)
      expect(Demo::Request.count).to eq(0)
    end

    # CA16, CA28: the state read in the process, under the SIRET of the portal.
    it 'submits an application whose diploma was delivered, and shows its summary' do
      stub_exchange_state(exchange, reference:, status: 'delivered')

      submit({ diploma_source: 'retrieve' }, oots_exchange: exchange)
      follow_redirect!

      expect(seen(page.at_css('.fr-alert--success'))).to include('Votre dossier a été déposé', 'rien n\'est conservé')
      summary = seen(page.at_css('dl.example-summary'))
      expect(summary).to include('Freja Marie Sørensen', '17 avril 2001', 'Infirmier', '20 avenue de Ségur, 75007 Paris',
        'Récupéré via OOTS', exchange)
      expect(state_read_under(entrance.requester_id, exchange)).to have_been_made.at_least_once
      expect(page.at_css('dl.example-summary a.fr-link')['href'])
        .to eq("/demonstration/diplome-etranger/dossier-depose/diplome/#{exchange}")
    end

    it 'shows a birthdate typed by hand that names no day as it was typed' do
      identify_visitor(userinfo: FranceConnectStubs::DANISH_USERINFO.merge('birthdate' => '1990-02-30'))

      submit({ diploma_source: 'upload', diploma_file: 'diplome-infirmier.pdf' })
      follow_redirect!

      expect(seen(page.at_css('dl.example-summary'))).to include('Freja Marie Sørensen, 1990-02-30')
    end

    # CA17.
    it 'submits an application by its file, by its name, and sends a reload back to the form' do
      expect {
        submit({ diploma_source: 'upload', diploma_file: 'diplome-infirmier.pdf' })
      }.not_to change(Demo::Request, :count)
      follow_redirect!

      expect(seen(page.at_css('dl.example-summary'))).to include('diplome-infirmier.pdf')

      get demonstration_example_submitted_application_path
      expect(response).to redirect_to(demonstration_example_application_path)
    end
  end

  # The diploma retrieved, fetched from the contract when the visitor opens it.
  describe 'the retrieved diploma' do
    let(:document_path) { "#{Settings.oots_france_url}/api/v1/evidence_requests/#{exchange}/document" }

    before do
      identify_visitor
      stub_request(:get, document_path)
        .to_return(status: 200, body: '%PDF-1.7 diplome', headers: { 'Content-Type' => 'application/pdf' })
    end

    it 'opens the evidence the contract holds, under a call token of the portal narrowed to the exchange' do
      stub_exchange_state(exchange, reference:, status: 'delivered')

      get demonstration_example_retrieved_diploma_path(exchange:)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq('application/pdf')
      expect(response.body).to eq('%PDF-1.7 diplome')
      expect(response.headers['Cache-Control']).to include('no-store')
      expect(response.headers['Content-Disposition']).to include('inline', 'diplome.pdf')
      fetched = a_request(:get, document_path).with do |request|
        JWT.decode(request.headers['Authorization'].delete_prefix('Bearer '), nil, false).first
          .slice('iss', 'exchange') == { 'iss' => entrance.requester_id, 'exchange' => exchange }
      end
      expect(fetched).to have_been_made.once
    end

    it "refuses another visitor's exchange without fetching its evidence" do
      stub_exchange_state(exchange, status: 'delivered',
        reference: Demo::Request.reference(journey_id: 'un-autre', requirement_uuid: requirement))

      get demonstration_example_retrieved_diploma_path(exchange:)

      expect(response).to have_http_status(:not_found)
      expect(a_request(:get, document_path)).not_to have_been_made
    end

    it 'downloads rather than shows a type a browser would run on this origin' do
      stub_exchange_state(exchange, reference:, status: 'delivered')
      stub_request(:get, document_path)
        .to_return(status: 200, body: '<script></script>', headers: { 'Content-Type' => 'text/html; charset=utf-8' })

      get demonstration_example_retrieved_diploma_path(exchange:)

      expect(response.headers['Content-Disposition']).to start_with('attachment')
    end

    it 'answers 503 when the contract refuses for another reason than the evidence gone' do
      stub_exchange_state(exchange, reference:, status: 'delivered')
      stub_request(:get, document_path).to_return(status: 503, body: { code: 'service_closed' }.to_json)

      get demonstration_example_retrieved_diploma_path(exchange:)

      expect(response).to have_http_status(:service_unavailable)
    end

    it 'answers 404 when the contract never received the evidence' do
      stub_exchange_state(exchange, reference:, status: 'delivered')
      stub_request(:get, document_path).to_return(status: 404, body: { code: 'evidence_not_received' }.to_json)

      get demonstration_example_retrieved_diploma_path(exchange:)

      expect(response).to have_http_status(:not_found)
    end

    it 'answers 404 once the contract no longer holds the evidence' do
      stub_exchange_state(exchange, reference:, status: 'delivered')
      stub_request(:get, document_path).to_return(status: 410, body: { code: 'evidence_erased' }.to_json)

      get demonstration_example_retrieved_diploma_path(exchange:)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'the token route' do
    before do
      identify_visitor
      stub_oots_france_public_keys
    end

    def ask(body = {})
      post demonstration_example_card_token_path, params: body.to_json,
        headers: { 'Content-Type' => 'application/json' }
    end

    def token = response.parsed_body['token']

    # CA19, RG31.
    it 'seals a beneficiary token under the SIRET of the portal, the fake FranceConnect+ said' do
      ask

      claims = JWT.decode(JWE.decrypt(token, oots_france_key), nil, false).first
      expect(claims).to include('iss' => '00000000000008', 'reference' => reference, 'fakeFranceConnect' => true)
    end

    # CA20.
    it 'seals a call token for an exchange of this visitor, and refuses another one' do
      stub_exchange_state(exchange, reference:)
      ask({ exchange: })
      expect(response).to have_http_status(:ok)
      expect(JWT.decode(token, nil, false).first).to include('iss' => '00000000000008', 'exchange' => exchange)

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
