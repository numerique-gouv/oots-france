require 'rails_helper'

RSpec.describe 'The page of the request card' do
  def page_html = response.parsed_body

  def rendered_text = page_html.tap { |html| html.css('.fr-sr-only, script').remove }.text.squish

  before do
    stub_code_list
    register_portal
  end

  describe 'GET /card/v1' do
    it 'is framed by the origins the registrations of the procedure declare, and by them alone (OOTS-351 RG2)' do
      stub_resolution

      get card_path(card_parameters)

      expect(response.headers['Content-Security-Policy']).to include("frame-ancestors #{CardContractStubs::PORTAL_ORIGIN}",
        "script-src 'self'")
      expect(response.headers).not_to have_key('X-Frame-Options')
    end

    # OOTS-499 RG2, CA1, CA4: the refusal alone, so that the loader learns why
    # without waiting.
    it 'is framed by any origin under a procedure no registration carries, to say why' do
      get card_path(card_parameters(procedure: 'R1'))

      expect(response.headers['Content-Security-Policy']).to include('frame-ancestors *')
      expect(rendered_text).to include("OOTS n'est pas disponible")
      expect(response.body).to include('data-card-reason="origin_not_registered"')
      expect(response.body).not_to include(%(action="#{card_request_path}"))
    end

    # OOTS-500 CA2, CA3, CA6: a page of the workstation, under `00` alone.
    describe 'a page of the workstation' do
      let(:local) { { procedure: '00', origin: 'http://localhost:8080', page: 'http://localhost:8080/dossier' } }

      it 'is framed under 00, whatever its port, with no registration declaring it' do
        stub_resolution

        get card_path(card_parameters(**local))
        expect(response.headers['Content-Security-Policy']).to include('frame-ancestors http://localhost:* http://127.0.0.1:*')
        expect(response.body).not_to include('data-card-reason')

        get card_path(card_parameters(procedure: '00', origin: 'http://127.0.0.1:3999', page: 'http://127.0.0.1:3999/'))
        expect(response.body).not_to include('data-card-reason')
      end

      it 'is refused under another procedure' do
        get card_path(card_parameters(**local, procedure: 'T1'))

        expect(response.body).to include('data-card-reason="origin_not_registered"')
      end

      {
        'joins the directories of production' => { 'COMMON_SERVICES_ENVIRONMENT' => 'prod' },
        'joins an API Particulier other than its staging' => { 'API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr' },
      }.each do |what, environment|
        it "is refused where the deployment #{what}" do
          with_environment(environment) { get card_path(card_parameters(**local)) }

          expect(response.body).to include('data-card-reason="origin_not_registered"')
        end
      end
    end

    it 'refuses a page of another origin than the one the loader names' do
      get card_path(card_parameters(page: 'https://ailleurs.exemple.fr/retour'))

      expect(response.body).to include('data-card-issue="unavailable"', 'data-card-reason="page_outside_origin"')
      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o)).not_to have_been_made
    end

    it 'says a page that names no procedure' do
      get card_path(card_parameters(procedure: ''))

      expect(response.body).to include('data-card-reason="no_procedure"')
    end

    it 'stands under the English wording of the requirement, in the deployment’s country (OOTS-351 RG9)' do
      stub_resolution

      get card_path(card_parameters)

      expect(rendered_text).to include('Proof of tertiary education diploma/certificate/degree')
      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o).with(query: hash_including('countryCode' => 'FR'))).to have_been_made
    end

    it 'offers the list of the countries and nothing to upload (OOTS-351 RG10, RG11)' do
      stub_resolution

      get card_path(card_parameters)

      expect(page_html.css('select[name="country"]')).to be_present
      expect(response.body).not_to include('type="file"')
    end

    it 'names the type and the provider above the button, which posts to the card (OOTS-351 RG13)' do
      stub_resolution

      get card_path(card_parameters)

      expect(rendered_text).to include('Diploma auprès de Ministère de l’Éducation')
      expect(response.body).to include(%(action="#{card_request_path}"))
    end

    it 'resolves in the line and outside the procedure the demonstration card names (OOTS-395 RG12, RG13)' do
      stub_resolution

      get card_path(card_parameters(specification: 'oots-edm:v1.2', requirementOutsideProcedure: '1'))

      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o)
        .with(query: hash_including('specification' => 'oots-edm:v1.2', 'requirementOutsideProcedure' => 'true'))).to have_been_made
      expect(page_html.css('input[name="specification"]').pluck('value')).to include('oots-edm:v1.2')
    end

    it 'names without a button a type whose provider does not announce the line asked (OOTS-395 RG12)' do
      stub_resolution(resolution_body([card_type(status: 'unannounced_specification')]))

      get card_path(card_parameters(specification: 'oots-edm:v1.2'))

      expect(rendered_text).to include('Ce fournisseur ne prend pas en charge OOTS 1.2')
      expect(response.body).not_to include(%(action="#{card_request_path}"))
    end

    it 'offers no button while a question waits for its answer (OOTS-351 RG14)' do
      question = { id: 'q-1', descriptions: { 'EN' => 'Which university?' }, type: 'string' }
      stub_resolution(resolution_body([card_type(status: 'classification_required', provider: nil, questions: [question])]))

      get card_path(card_parameters)

      expect(rendered_text).to include('Which university?')
      expect(response.body).not_to include(%(action="#{card_request_path}"))
    end

    it 'asks a boolean question with two choices and a codelist in its list, on the answers given (chapter 3.1.4 §4.4.3.3)' do
      boolean = { id: 'q-oui', descriptions: { 'EN' => 'Graduated?' }, type: 'boolean' }
      codelist = { id: 'q-liste', descriptions: { 'EN' => 'Which level?' }, type: 'codelist',
                   values: [{ code: 'L', label: 'Licence' }, { code: 'M', label: 'Master' }] }
      stub_resolution(resolution_body([card_type(status: 'classification_required', provider: nil,
        questions: [boolean, codelist])]))

      get card_path(card_parameters(answers: { CardContractStubs::DIPLOMA => { 'q-liste' => 'M' } }))

      prefix = "answers[#{CardContractStubs::DIPLOMA}]"
      expect(page_html.css(%(input[type=radio][name="#{prefix}[q-oui]"])).pluck('value')).to eq(%w[true false])
      expect(page_html.css(%(select[name="#{prefix}[q-liste]"] option)).pluck('value')).to include('L', 'M')
      expect(page_html.at_css(%(select[name="#{prefix}[q-liste]"] option[selected]))['value']).to eq('M')
    end

    it 'says a country declaring no provider apart from one that could not answer (OOTS-351 RG24)' do
      stub_resolution(resolution_body([card_type(status: 'no_provider')]))
      get card_path(card_parameters)
      expect(rendered_text).to include('France ne déclare aucun fournisseur pour ce justificatif')
      expect(response.body).to include('data-card-issue="unavailable"', 'data-card-reason="nothing_to_ask"')

      stub_resolution(resolution_body([card_type(status: 'directory_unanswered', provider: nil)]))
      get card_path(card_parameters)
      expect(rendered_text).to include("France n'a pas pu répondre pour ce justificatif")
    end

    it 'says OOTS unavailable where the resolution refuses the procedure (OOTS-351 RG34)' do
      stub_resolution({ code: 'unknown_procedure', error: 'Démarche inconnue' }, status: 422)

      get card_path(card_parameters)

      expect(response.body).to include('data-card-issue="unavailable"', 'data-card-reason="resolution_refused"')
      expect(response.body).not_to include(%(action="#{card_request_path}"))
    end

    it 'is read in English when the loader asks so (OOTS-351 RG30)' do
      stub_resolution

      get card_path(card_parameters(lang: 'en'))

      expect(rendered_text).to include('Request the document')
    end

    describe 'the country the portal opens the card on (OOTS-493)' do
      def chosen_country = page_html.at_css('select[name="country"] option[selected]')&.[]('value')

      # CA1, CA2, CA6: the list stays, and opening asks only the resolution.
      it 'opens on the country the portal names, whatever its case, the list still offered' do
        stub_resolution(resolution_body(country: 'BE'))
        allow(Rails.logger).to receive(:warn)

        get card_path(card_parameters(defaultCountry: 'be'))

        expect(resolution_requested_in('BE')).to have_been_made
        expect(chosen_country).to eq('BE')
        expect(Rails.logger).not_to have_received(:warn)
        expect(page_html.css('select[name="country"] option').size).to be > 1
        expect(a_request(:post, /#{Settings.oots_france_url}/o)).not_to have_been_made
      end

      # CA13: every form carries the portal's country, apart from the user's.
      it 'carries the portal’s country in its forms, for a reload to come back to it' do
        stub_resolution(resolution_body(country: 'BE'))

        get card_path(card_parameters(defaultCountry: 'BE'))

        expect(page_html.css('input[name="defaultCountry"]').pluck('value').uniq).to eq(['BE'])
      end

      # CA4
      it 'opens on France where the portal names none, or an empty one, logging nothing' do
        stub_resolution
        allow(Rails.logger).to receive(:warn)

        ['', nil].each do |named|
          get card_path(card_parameters(defaultCountry: named))

          expect(chosen_country).to eq('FR')
        end
        expect(Rails.logger).not_to have_received(:warn)
      end

      # CA5: `EU` is of `OOTS_Country`, and not offered.
      it 'opens on France on a country the card does not offer, and logs it' do
        stub_resolution
        allow(Rails.logger).to receive(:warn)

        %w[XX EU].each do |named|
          get card_path(card_parameters(defaultCountry: named))

          expect(chosen_country).to eq('FR')
          expect(Rails.logger).to have_received(:warn).with(/"T1".*"#{CardContractStubs::PORTAL_ORIGIN}".*"#{named}"/)
        end
      end
    end

    it 'waits for the call tokens of the exchanges the portal names, asking nothing yet (OOTS-351 RG20)' do
      get card_path(card_parameters(exchange: 'aaaa-1 bbbb-2'))

      expect(response.body).to include('data-exchanges="aaaa-1 bbbb-2"')
      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o)).not_to have_been_made
    end
  end

  describe 'POST /card/v1/resume' do
    let(:exchange_id) { DemoContractStubs::ACCEPTED_EXCHANGE }

    it 'resumes the card in the country and on the type of the request its memory keeps (OOTS-351 RG20)' do
      stub_resolution(resolution_body(country: 'DE'))
      card_request(country_code: 'DE', evidence_type_name: 'Diploma', provider_name: 'Ministère de l’Éducation')
      stub_exchange_state(exchange_id, status: 'sent')

      post card_resume_path, params: card_parameters(tokens: { exchange_id => card_call_token(exchange_id) })

      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o).with(query: hash_including('countryCode' => 'DE'))).to have_been_made
      expect(response.body).to include(%(data-exchange="#{exchange_id}"))
      expect(page_html.css('select[name="country"]')).to be_empty
    end

    # OOTS-493 CA7: the country of the exchange, not the portal's.
    it 'resumes the card in the country of its memory, whatever country the portal names' do
      stub_resolution(resolution_body(country: 'DE'))
      card_request(country_code: 'DE', evidence_type_name: 'Diploma', provider_name: 'Ministère de l’Éducation')
      stub_exchange_state(exchange_id, status: 'sent')

      post card_resume_path, params: card_parameters(defaultCountry: 'BE',
        tokens: { exchange_id => card_call_token(exchange_id) })

      expect(resolution_requested_in('DE')).to have_been_made
      expect(resolution_requested_in('BE')).not_to have_been_made
    end

    it 'resumes the card on the answers its memory keeps' do
      stub_resolution
      card_request(provider_classifications: { 'q-1' => 'Sorbonne' })
      stub_exchange_state(exchange_id, status: 'sent')

      post card_resume_path, params: card_parameters(tokens: { exchange_id => card_call_token(exchange_id) })

      answered = { 'providerClassification' => { CardContractStubs::DIPLOMA => { 'q-1' => 'Sorbonne' } } }
      expect(a_request(:get, /#{CardContractStubs::RESOLUTION_PATH}/o).with(query: hash_including(answered))).to have_been_made
    end

    it 'offers no button again for a document whose exchange the memory forgot, the other still kept' do
      forgotten = 'aaaaaaaa-0000-4000-8000-000000000004'
      named = card_named(card_type, card_type(CardContractStubs::TRANSCRIPT, label: 'Transcript'))
      stub_resolution(resolution_body([card_type, card_type(CardContractStubs::TRANSCRIPT, label: 'Transcript')]))
      card_request(combination: named)
      stub_exchange_state(exchange_id, status: 'delivered')
      stub_exchange_state(forgotten, status: 'sent')

      post card_resume_path, params: card_parameters(tokens: { exchange_id => card_call_token(exchange_id),
                                                               forgotten => card_call_token(forgotten) })

      blocks = response.parsed_body.css('[data-card-request-block]')
      expect(blocks.pluck('data-state')).not_to include('idle')
      expect(blocks.pluck('data-exchange')).to contain_exactly(exchange_id, forgotten)
    end

    it 'says the status alone of an exchange its memory no longer keeps (OOTS-351 RG45)' do
      stub_resolution
      stub_exchange_state(exchange_id, status: 'declined')

      post card_resume_path, params: card_parameters(tokens: { exchange_id => card_call_token(exchange_id) })

      expect(rendered_text).to include("Aucun document n'a été envoyé à cette démarche")
      expect(response.body).to include('data-issue="declined"')
    end
  end
end
