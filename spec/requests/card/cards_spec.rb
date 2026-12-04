require 'rails_helper'

RSpec.describe 'The page of the request card' do
  def page_html = response.parsed_body

  def rendered_text = page_html.tap { |html| html.css('.fr-sr-only, script').remove }.text.squish

  before do
    stub_code_list
    register_portal
  end

  describe 'GET /carte/v1' do
    it 'is framed by the origins the registrations of the procedure declare, and by them alone (RG2)' do
      stub_resolution

      get card_path(card_parameters)

      expect(response.headers['Content-Security-Policy']).to eq("frame-ancestors #{CardContractStubs::PORTAL_ORIGIN}")
      expect(response.headers).not_to have_key('X-Frame-Options')
    end

    it 'is framed by nobody under a procedure no registration carries' do
      get card_path(card_parameters(demarche: 'R1'))

      expect(response.headers['Content-Security-Policy']).to eq("frame-ancestors 'none'")
      expect(rendered_text).to include("OOTS n'est pas disponible")
    end

    it 'refuses a page of another origin than the one the loader names' do
      get card_path(card_parameters(page: 'https://ailleurs.exemple.fr/retour'))

      expect(response.body).to include('data-card-issue="indisponible"')
      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o)).not_to have_been_made
    end

    it 'stands under the English wording of the requirement, in the deployment’s country (RG9)' do
      stub_resolution

      get card_path(card_parameters)

      expect(rendered_text).to include('Proof of tertiary education diploma/certificate/degree')
      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o).with(query: hash_including('codePays' => 'FR'))).to have_been_made
    end

    it 'offers the list of the countries and nothing to upload (RG10, RG11)' do
      stub_resolution

      get card_path(card_parameters)

      expect(page_html.css('select[name="pays"]')).to be_present
      expect(response.body).not_to include('type="file"')
    end

    it 'names the type and the provider above the button, which posts to the card (RG13)' do
      stub_resolution

      get card_path(card_parameters)

      expect(rendered_text).to include('Diploma auprès de Ministère de l’Éducation')
      expect(response.body).to include(%(action="#{card_request_path}"))
    end

    it 'offers no button while a question waits for its answer (RG14)' do
      question = { id: 'q-1', libelles: { 'EN' => 'Which university?' }, type: 'string' }
      stub_resolution(resolution_body([card_type(statut: 'classification_requise', fournisseur: nil, questions: [question])]))

      get card_path(card_parameters)

      expect(rendered_text).to include('Which university?')
      expect(response.body).not_to include(%(action="#{card_request_path}"))
    end

    it 'says a country declaring no provider apart from one that could not answer (RG24)' do
      stub_resolution(resolution_body([card_type(statut: 'aucun_fournisseur')]))
      get card_path(card_parameters)
      expect(rendered_text).to include('France ne déclare aucun fournisseur pour ce justificatif')
      expect(response.body).to include('data-card-issue="indisponible"')

      stub_resolution(resolution_body([card_type(statut: 'annuaire_sans_reponse', fournisseur: nil)]))
      get card_path(card_parameters)
      expect(rendered_text).to include("France n'a pas pu répondre pour ce justificatif")
    end

    it 'says OOTS unavailable where the resolution refuses the procedure (RG34)' do
      stub_resolution({ code: 'demarche_inconnue', erreur: 'Démarche inconnue' }, status: 422)

      get card_path(card_parameters)

      expect(response.body).to include('data-card-issue="indisponible"')
      expect(response.body).not_to include(%(action="#{card_request_path}"))
    end

    it 'is read in English when the loader asks so (RG30)' do
      stub_resolution

      get card_path(card_parameters(lang: 'en'))

      expect(rendered_text).to include('Request the document')
    end

    it 'waits for the call tokens of the exchanges the portal names, asking nothing yet (RG20)' do
      get card_path(card_parameters(echange: 'aaaa-1 bbbb-2'))

      expect(response.body).to include('data-exchanges="aaaa-1 bbbb-2"')
      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o)).not_to have_been_made
    end
  end

  describe 'POST /carte/v1/reprise' do
    let(:exchange_id) { DemoContractStubs::ACCEPTED_EXCHANGE }

    it 'resumes the card in the country and on the type of the request its memory keeps (RG20)' do
      stub_resolution(resolution_body(country: 'DE'))
      card_request(country_code: 'DE', evidence_type_name: 'Diploma', provider_name: 'Ministère de l’Éducation')
      stub_exchange_state(exchange_id, statut: 'sent')

      post card_resume_path, params: card_parameters(jetons: { exchange_id => card_call_token(exchange_id) })

      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o).with(query: hash_including('codePays' => 'DE'))).to have_been_made
      expect(response.body).to include(%(data-exchange="#{exchange_id}"))
      expect(page_html.css('select[name="pays"]')).to be_empty
    end

    it 'says the status alone of an exchange its memory no longer keeps (RG45)' do
      stub_resolution
      stub_exchange_state(exchange_id, statut: 'declined')

      post card_resume_path, params: card_parameters(jetons: { exchange_id => card_call_token(exchange_id) })

      expect(rendered_text).to include("Aucun document n'a été envoyé à cette démarche")
      expect(response.body).to include('data-issue="declined"')
    end
  end
end
