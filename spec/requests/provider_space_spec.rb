require 'rails_helper'

RSpec.describe 'ProviderSpace' do
  let(:agent_email) { 'c.durand@bourses-exemple.gouv.fr' }
  let(:siret) { '00000000000017' }
  let(:address) { 'https://api.bourses-exemple.gouv.fr' }
  let!(:registration) do
    RequesterRegistration.register!(
      siret:, name: "Service des bourses de l'enseignement supérieur", agent_emails: [agent_email],
      jwks_url: "#{address}/auth/public_keys", delivery_url: "#{address}/oots/justificatifs",
      origins: ['https://www.bourses-exemple.gouv.fr', 'https://recette.bourses-exemple.gouv.fr'],
      procedures: { 'T1' => nil, 'T2' => 'Décret n° 2026-000 du 5 janvier 2026, article 4', '00' => nil }
    )
  end

  let(:page) { response.parsed_body }
  let(:t2_label) { 'Déposer une demande initiale d’admission dans un établissement public d’enseignement supérieur' }
  let(:t2_name) { 'Submitting an initial application for admission to public tertiary education institution' }

  def text = page.at_css('main').text.squish

  def header_text = page.at_css('header').text.squish

  def sign_in(email: agent_email, siret: self.siret)
    return_from_pro_connect_to_provider_space(email:, siret:)
    expect(response).to redirect_to(provider_space_root_path)
    get provider_space_root_path
  end

  def form_values(**changes)
    { origins: registration.origins.join("\n"), jwks_url: registration.jwks_url,
      delivery_url: registration.delivery_url,
      exemptions: { 'T2' => { exempted: '1', basis: 'Décret n° 2026-000 du 5 janvier 2026, article 4' } } }
      .merge(changes)
  end

  before do
    allow(Settings).to receive(:oots_france_url).and_return('https://oots.example.fr')
    # Every name the form carries held public: the deployment runs over TLS, so
    # its addresses are resolved (OOTS-401).
    allow(PublicHost).to receive(:addresses).and_return(['93.184.215.14'])
    stub_code_list(procedures: { 'T1' => CodeListStubs::STUDY_FINANCING_LABEL, 'T2' => t2_label },
      procedure_names: { 'T1' => CodeListStubs::STUDY_FINANCING_NAME, 'T2' => t2_name })
  end

  describe 'GET /espace-fournisseur' do
    # CA1
    it 'offers ProConnect to a browser without a session, under the header of the site without its menu' do
      stub_pro_connect

      get provider_space_root_path

      expect(response).to have_http_status(:ok)
      expect(page.at_css('h1').text).to eq('Espace du fournisseur de service')
      expect(page.css("form[action='/espace-fournisseur/session'] .fr-connect")).to be_present
      expect(page.css('.fr-header__menu-links a')).to be_empty
      expect(page.css('.fr-header__tools-links .fr-btns-group a').map { it.text.squish })
        .to eq(['Contact', 'Espace fournisseur', 'Administration'])
      expect(page.at_css('.fr-header__tools-links a[aria-current=page]').text.squish).to eq('Espace fournisseur')
    end

    it 'says the space cannot open where no ProConnect is declared' do
      undeclare_pro_connect

      get provider_space_root_path

      expect(text).to include("Aucun ProConnect n'est déclaré")
    end

    # CA1, CA11
    context 'when the agent is named on the registration of their SIRET' do
      before { sign_in }

      it "shows their address and the sign-out among the header's tools" do
        expect(page.at_css('.fr-header__tools-links p').text.squish).to eq(agent_email)
        expect(page.css("form[action='/espace-fournisseur/session'] button").text.squish).to eq('Se déconnecter')
        expect(header_text).not_to include('Administration')
      end

      it 'shows what the registration declares, without a single field' do
        expect(page.at_css('h1').text).to eq("Service des bourses de l'enseignement supérieur")
        expect(text).to include('SIRET 000 000 000 00017', 'https://www.bourses-exemple.gouv.fr',
          'https://recette.bourses-exemple.gouv.fr', "#{address}/auth/public_keys", "#{address}/oots/justificatifs")
        expect(page.css('main input, main textarea, main select')).to be_empty
      end

      it 'titles each procedure by its code and its name, 00 by its code alone, with its exemption' do
        cards = page.css('.fr-card').to_h { [it.at_css('.fr-card__title').text.squish, it.at_css('.fr-card__desc').text.squish] }

        expect(cards.keys).to eq(['00', "T1 #{CodeListStubs::STUDY_FINANCING_LABEL}", "T2 #{t2_label}"])
        expect(cards["T2 #{t2_label}"]).to eq('Dispensée de prévisualisation. Base légale de la dispense ' \
                                              'Décret n° 2026-000 du 5 janvier 2026, article 4')
        expect(cards['00']).to eq("La prévisualisation est offerte à l'usager.")
      end

      it 'leads to the form by « Modifier »' do
        expect(page.css('main a').find { it.text.squish == 'Modifier' }['href']).to eq('/espace-fournisseur/modifier')
      end

      describe 'the form « Modifier » leads to' do
        before { get provider_space_edit_path }

        it 'carries what the registration declares, and leads back without saving' do
          expect(page.at_css('textarea[name=origins]').text.strip)
            .to eq("https://www.bourses-exemple.gouv.fr\nhttps://recette.bourses-exemple.gouv.fr")
          expect(page.at_css('input[name=jwks_url]')['value']).to eq("#{address}/auth/public_keys")
          expect(page.at_css('input[name=delivery_url]')['value']).to eq("#{address}/oots/justificatifs")
          expect(page.at_css('input[name="exemptions[T2][exempted]"]')['checked']).to be_present
          expect(page.at_css('input[name="exemptions[T1][exempted]"]')['checked']).to be_nil
          expect(page.at_css('input[name="exemptions[T2][basis]"]')['value'])
            .to eq('Décret n° 2026-000 du 5 janvier 2026, article 4')
          expect(page.css('main a').find { it.text.squish == 'Annuler' }['href']).to eq('/espace-fournisseur')
        end

        # CA12, CA13; OOTS-351 RG38 for the help of the origins.
        it 'offers no field for the SIRET, the name, the procedures nor the agents, and says what the origins govern' do
          expect(page.css('main form input, main form textarea').pluck('name').compact.uniq).to contain_exactly(
            '_method', 'origins', 'jwks_url', 'delivery_url',
            *%w[00 T1 T2].flat_map { ["exemptions[#{it}][exempted]", "exemptions[#{it}][basis]"] }
          )
          expect(page.at_css('label[for=provider-space-origins]').text.squish).to include(
            'La carte de demande ne s\'affiche que dans les pages de ces origines',
          )
          expect(page.at_css('label[for=provider-space-delivery-url]').text.squish).to eq(
            'Adresse de réception (facultatif) OOTS-France y envoie chaque justificatif, signé. Laissée vide, ' \
            'votre serveur récupère chaque justificatif par GET /api/v1/evidence_requests/{exchange}/document, dans les 24 heures.',
          )
        end
      end
    end

    it 'shows the form to a named agent alone' do
      sign_in(email: 'j.petit@bourses-exemple.gouv.fr')

      get provider_space_edit_path

      expect(response).to have_http_status(:forbidden)
      expect(page.css('form textarea')).to be_empty
    end

    # CA6
    it 'tells an agent whose SIRET nobody registered to write to the team, and creates nothing' do
      expect { sign_in(siret: '00000000000042') }.not_to change(RequesterRegistration, :count)

      expect(response).to have_http_status(:forbidden)
      expect(page.at_css('h1').text).to eq("Votre SIRET n'est pas inscrit")
      expect(text).to include('000 000 000 00042', 'oots@numerique.gouv.fr')
      expect(page.css('main a').pluck('href')).to contain_exactly(ApplicationHelper::TEAM_MAIL_ADDRESS, '/raccorder')
    end

    # OOTS-500 RG8: no registration holds the test requester, so no space opens on it.
    it 'opens nothing under the identifier of the test requester' do
      sign_in(siret: TestRequester::ID)

      expect(response).to have_http_status(:forbidden)
      expect(page.at_css('h1').text).to eq("Votre SIRET n'est pas inscrit")
    end

    # CA3, CA7
    context 'when the agent is of the SIRET but not named' do
      before { sign_in(email: 'j.petit@bourses-exemple.gouv.fr') }

      it 'names the service provider and nothing else of the registration' do
        expect(response).to have_http_status(:forbidden)
        expect(page.at_css('h1').text).to eq("Vous n'êtes pas nommé pour ce fournisseur de service")
        expect(text).to include("Service des bourses de l'enseignement supérieur", 'oots@numerique.gouv.fr')
        expect(page.css('main a').pluck('href')).to eq([ApplicationHelper::TEAM_MAIL_ADDRESS])
        expect(response.body).not_to include('bourses-exemple.gouv.fr/auth', 'recette.bourses-exemple')
      end

      it 'saves nothing it is sent' do
        patch provider_space_path, params: form_values(jwks_url: 'https://ailleurs.example/cles')

        expect(response).to have_http_status(:forbidden)
        expect(registration.reload.jwks_url).to eq("#{address}/auth/public_keys")
      end
    end

    it 'opens to nobody a registration that names no agent' do
      registration.update!(agent_emails: [])

      sign_in

      expect(page.at_css('h1').text).to eq("Vous n'êtes pas nommé pour ce fournisseur de service")
    end

    # CA4
    it 'does not open under the same address and another SIRET' do
      RequesterRegistration.register!(siret: '00000000000025', name: 'Autre fournisseur',
        jwks_url: 'https://autre.example/cles', delivery_url: 'https://autre.example/reception')

      sign_in(siret: '00000000000025')

      expect(response).to have_http_status(:forbidden)
      expect(text).not_to include('bourses')
    end

    # CA5
    it 'closes at the next request once the team withdraws the agent, or the registration' do
      sign_in
      registration.update!(agent_emails: [])

      get provider_space_root_path
      expect(response).to have_http_status(:forbidden)

      RequesterRegistration.withdraw(siret)
      get provider_space_root_path
      expect(page.at_css('h1').text).to eq("Votre SIRET n'est pas inscrit")
    end

    # CA17
    it 'reads in English, procedure names included, once the reader chose it' do
      cookies[ChosenLanguage::COOKIE] = 'en'
      sign_in

      expect(text).to include('Your portal', 'Origins of your portal', 'The preview is offered to the user.', 'Edit')
      expect(page.css('.fr-card__title').map { it.text.squish }).to include("T1 #{CodeListStubs::STUDY_FINANCING_NAME}")
      expect(text).not_to include('Votre', 'démarche')

      get provider_space_edit_path
      form = response.parsed_body.at_css('main').text.squish
      expect(form).to include('Exempt this procedure from the preview', 'Save', 'Cancel')
      expect(form).not_to include('Votre', 'démarche')
    end
  end

  describe 'GET /espace-fournisseur/proconnect/retour_connexion' do
    # CA8
    it 'opens nothing on a return without a SIRET, and says so on the sign-in page' do
      return_from_pro_connect_to_provider_space(email: agent_email, siret: nil)

      expect(response).to redirect_to(provider_space_root_path)
      expect(session[:provider_agent]).to be_nil
      follow_redirect!
      expect(text).to include("La connexion par ProConnect n'a pas abouti. Réessayez.")
      expect(page.css('.fr-connect')).to be_present
    end

    it 'keeps the ID Token for the sign-out, apart from the console' do
      sign_in

      expect(cookies[:provider_space_pro_connect_id_token]).to be_present
      expect(cookies[:pro_connect_id_token]).to be_blank
    end
  end

  # CA9
  describe 'the two sessions' do
    it 'renews the session at the sign-in' do
      get provider_space_root_path
      before = session.id

      sign_in

      expect(session.id).not_to eq(before)
    end

    it 'opens nothing on a return replayed with the same state' do
      stub_pro_connect(email: agent_email)
      stub_pro_connect_userinfo({ 'sub' => ProConnectStubs::AGENT_SUB, 'email' => agent_email, 'siret' => siret })
      departure = depart_for_pro_connect(provider_space_session_path)
      stub_pro_connect_tokens(signed_by_pro_connect(pro_connect_id_token_claims(nonce: departure.fetch('nonce'))))
      returned = { code: 'un-code', state: departure.fetch('state') }
      get provider_space_pro_connect_login_callback_path, params: returned
      delete provider_space_session_path

      get provider_space_pro_connect_login_callback_path, params: returned

      expect(session[:provider_agent]).to be_nil
    end

    it 'opens nothing on a return the console departed for' do
      stub_pro_connect(email: agent_email)
      stub_pro_connect_userinfo({ 'sub' => ProConnectStubs::AGENT_SUB, 'email' => agent_email, 'siret' => siret })
      departure = depart_for_pro_connect

      get provider_space_pro_connect_login_callback_path, params: { code: 'un-code', state: departure.fetch('state') }

      expect(response).to redirect_to(provider_space_root_path)
      expect(session[:provider_agent]).to be_nil
    end

    it 'opens nothing under /admin, even to an address of an admitted domain' do
      registration.update!(agent_emails: [ProConnectStubs::AGENT_EMAIL])

      sign_in(email: ProConnectStubs::AGENT_EMAIL)
      expect(page.at_css('h1').text).to eq("Service des bourses de l'enseignement supérieur")

      get admin_root_path
      expect(response).to redirect_to(new_admin_session_path)
      expect(session[:agent_email]).to be_nil
    end

    it 'does not open the space to an agent signed into the console' do
      registration.update!(agent_emails: [ProConnectStubs::AGENT_EMAIL])
      sign_in_console

      get provider_space_root_path

      expect(page.at_css('h1').text).to eq('Espace du fournisseur de service')
      expect(page.css('.fr-connect')).to be_present
    end

    def sign_in_console
      return_from_pro_connect
      expect(response).to redirect_to(admin_root_path)
    end
  end

  describe 'what an agent the space does not admit sends' do
    it 'saves nothing without a session, and offers the sign-in' do
      stub_pro_connect

      patch provider_space_path, params: form_values(jwks_url: 'https://ailleurs.example/cles')

      expect(page.at_css('h1').text).to eq('Espace du fournisseur de service')
      expect(registration.reload.jwks_url).to eq("#{address}/auth/public_keys")
    end

    it 'shows no form without a session' do
      stub_pro_connect

      get provider_space_edit_path

      expect(response.parsed_body.css('form textarea')).to be_empty
    end

    # CA2, CA3: the SIRET and the domain of the address, never the address.
    describe 'the log line of an agent turned away' do
      def logged_lines
        lines = []
        allow(Rails.logger).to receive(:warn) { lines << it }
        yield

        lines
      end

      it 'gives the SIRET and the domain of an agent not named' do
        lines = logged_lines { sign_in(email: 'j.petit@mairie-exemple.fr') }

        expect(lines).to include(
          "Espace du fournisseur de service refusé, utilisateur ProConnect non nommé sur l'inscription : #{siret}, " \
          "domaine de l'adresse : mairie-exemple.fr",
        )
        expect(lines.join).not_to include('j.petit@')
      end

      it 'gives the SIRET and the domain of an agent whose SIRET nobody registered' do
        lines = logged_lines { sign_in(email: 'agent@mairie-exemple.fr', siret: '00000000000042') }

        expect(lines).to include(
          'Espace du fournisseur de service refusé, SIRET sans inscription : 00000000000042, ' \
          "domaine de l'adresse : mairie-exemple.fr",
        )
        expect(lines.join).not_to include('agent@mairie-exemple.fr')
      end

      it 'says the domain is absent rather than write what has none' do
        lines = logged_lines { sign_in(email: 'sans-arobase', siret: '00000000000042') }

        expect(lines).to include(
          "Espace du fournisseur de service refusé, SIRET sans inscription : 00000000000042, domaine de l'adresse : absent",
        )
        expect(lines.join).not_to include('sans-arobase')
      end
    end

    # CA5: the page still shows the refused agent their address.
    it 'leaves the address in the header of the page a refused agent reads' do
      sign_in(email: 'agent@mairie-exemple.fr', siret: '00000000000042')

      expect(header_text).to include('agent@mairie-exemple.fr')
    end

    it 'saves nothing under a SIRET nobody registered' do
      sign_in(siret: '00000000000042')

      patch provider_space_path, params: form_values(jwks_url: 'https://ailleurs.example/cles')

      expect(response).to have_http_status(:forbidden)
      expect(registration.reload.jwks_url).to eq("#{address}/auth/public_keys")
    end
  end

  describe 'PATCH /espace-fournisseur' do
    before { sign_in }

    # CA12, CA16
    it 'saves an origin added on a line and an exemption with its basis, valid from the next request' do
      patch provider_space_path, params: form_values(
        origins: "https://www.bourses-exemple.gouv.fr\r\nhttps://recette.bourses-exemple.gouv.fr\r\nhttps://demo.bourses-exemple.gouv.fr\r\n",
        exemptions: { 'T1' => { exempted: '1', basis: 'Arrêté de test' },
                      'T2' => { exempted: '1', basis: 'Décret n° 2026-000 du 5 janvier 2026, article 4' } },
      )

      expect(response).to redirect_to(provider_space_root_path)
      follow_redirect!
      expect(text).to include("Raccordement enregistré. Il s'applique dès votre prochaine demande.")
      expect(registration.reload.origins.last).to eq('https://demo.bourses-exemple.gouv.fr')
      expect(registration.to_evidence_requester.preview_exemptions).to contain_exactly('T1', 'T2')
    end

    # What a browser sends for an unticked box: its basis field, and no box.
    it 'lifts an exemption whose box is unticked' do
      patch provider_space_path,
        params: form_values(exemptions: { 'T2' => { basis: 'Décret n° 2026-000 du 5 janvier 2026, article 4' } })

      expect(registration.reload.to_evidence_requester.preview_exemptions).to be_empty
    end

    # A form opened before the team added a procedure does not carry it.
    it 'keeps the exemption of a procedure the form does not carry' do
      patch provider_space_path, params: form_values(exemptions: { 'T1' => { basis: '' } })

      expect(response).to redirect_to(provider_space_root_path)
      expect(registration.reload.to_evidence_requester.preview_exemptions).to eq(['T2'])
    end

    it 'takes malformed exemptions for none carried, rather than failing' do
      patch provider_space_path, params: form_values(exemptions: { 'T2' => 'oui' })

      expect(response).to redirect_to(provider_space_root_path)
      expect(registration.reload.to_evidence_requester.preview_exemptions).to eq(['T2'])
    end

    it 'refuses an emptied key set address, under the field' do
      patch provider_space_path, params: form_values(jwks_url: '')

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at_css('#provider-space-jwks-url-refusal').text)
        .to eq("L'adresse de vos clés publiques doit être une adresse absolue en https://.")
      expect(registration.reload.jwks_url).to eq("#{address}/auth/public_keys")
    end

    # CA1 of OOTS-401: the literal resolved as the connection would, where this
    # deployment runs over TLS — which signing in stubbed otherwise.
    it 'refuses a key set address on an internal host, under the field' do
      allow(Settings).to receive(:oots_france_url).and_return('https://oots.example.fr')
      allow(PublicHost).to receive(:addresses).with('127.0.0.1').and_call_original

      patch provider_space_path, params: form_values(jwks_url: 'https://127.0.0.1/cles')

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at_css('#provider-space-jwks-url-refusal').text).to eq(
        "L'adresse de vos clés publiques doit désigner un hôte public : une adresse interne ou privée est refusée.",
      )
      expect(registration.reload.jwks_url).to eq("#{address}/auth/public_keys")
    end

    # CA2 of OOTS-401.
    it 'refuses a delivery address on the metadata address of a cloud, under the field' do
      allow(Settings).to receive(:oots_france_url).and_return('https://oots.example.fr')
      allow(PublicHost).to receive(:addresses).with('169.254.169.254').and_call_original

      patch provider_space_path, params: form_values(delivery_url: 'https://169.254.169.254/latest')

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at_css('#provider-space-delivery-url-refusal').text).to eq(
        "L'adresse de réception doit désigner un hôte public : une adresse interne ou privée est refusée.",
      )
      expect(registration.reload.delivery_url).to eq("#{address}/oots/justificatifs")
    end

    # CA10
    it 'changes the registration of its SIRET alone, whatever the form adds' do
      other = RequesterRegistration.register!(siret: '00000000000025', name: 'Autre fournisseur',
        jwks_url: 'https://autre.example/cles', delivery_url: 'https://autre.example/reception',
        procedures: { 'R1' => nil })

      patch provider_space_path, params: form_values(siret: other.siret, name: 'Renommé',
        jwks_url: 'https://www.bourses-exemple.gouv.fr/cles', exemptions: { 'R1' => { exempted: '1', basis: 'X' } })

      expect(registration.reload).to have_attributes(name: "Service des bourses de l'enseignement supérieur",
        jwks_url: 'https://www.bourses-exemple.gouv.fr/cles')
      expect(other.reload).to have_attributes(name: 'Autre fournisseur', jwks_url: 'https://autre.example/cles')
      expect(other.to_evidence_requester.preview_exemptions).to be_empty
    end

    # CA13: without a delivery address, the evidence is withdrawn.
    it 'saves an emptied delivery address as none, which the space then says' do
      patch provider_space_path, params: form_values(delivery_url: '')

      expect(response).to redirect_to(provider_space_root_path)
      expect(registration.reload.delivery_url).to be_nil
      follow_redirect!
      expect(text).to include('Aucune : votre serveur récupère chaque justificatif par GET ' \
                              '/api/v1/evidence_requests/{exchange}/document, dans les 24 heures.')
    end

    it 'refuses a delivery address that is no https address, under the field' do
      patch provider_space_path, params: form_values(delivery_url: 'reception')

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at_css('#provider-space-delivery-url-refusal').text)
        .to eq("L'adresse de réception doit être une adresse absolue en https://.")
      expect(registration.reload.delivery_url).to eq("#{address}/oots/justificatifs")
    end

    # CA14, CA15
    context 'when an origin carries a path and an exemption has no basis' do
      let(:refused) do
        form_values(origins: "https://www.bourses-exemple.gouv.fr\nhttps://www.bourses-exemple.gouv.fr/demande",
          exemptions: { 'T1' => { exempted: '1', basis: '' } })
      end

      it 'saves nothing, counts the two fields, says each refusal and keeps the input' do
        patch provider_space_path, params: refused

        expect(response).to have_http_status(:unprocessable_content)
        expect(page.at_css('.fr-alert--error').text.squish).to eq("Rien n'a été enregistré : 2 champs sont à corriger.")
        expect(page.at_css('#provider-space-origins-refusal').text).to eq(
          'Les origines doivent nommer un schéma, un hôte et au plus un port, sans chemin : ' \
          'https://www.bourses-exemple.gouv.fr/demande',
        )
        expect(page.at_css('#provider-space-exemption-t1-basis-refusal').text)
          .to eq('Indiquez la base légale pour enregistrer une dispense de prévisualisation.')
        expect(page.at_css('textarea[name=origins]').text).to include('https://www.bourses-exemple.gouv.fr/demande')
        expect(page.at_css('input[name="exemptions[T1][exempted]"]')['checked']).to be_present
        expect(registration.reload.origins).not_to include('https://www.bourses-exemple.gouv.fr/demande')
        expect(registration.to_evidence_requester.preview_exemptions).to eq(['T2'])
      end

      it 'says them in English once the reader chose it' do
        cookies[ChosenLanguage::COOKIE] = 'en'

        patch provider_space_path, params: refused

        expect(page.css('.fr-error-text').map(&:text)).to contain_exactly(
          'Origins must name a scheme, a host and at most a port, without a path: ' \
          'https://www.bourses-exemple.gouv.fr/demande',
          'Give the legal basis to save an exemption from the preview.',
        )
        expect(page.at_css('.fr-alert--error').text.squish).to eq('Nothing was saved: 2 fields need correcting.')
      end
    end
  end

  describe 'DELETE /espace-fournisseur/session' do
    it 'closes the space here alone where no ProConnect is declared' do
      sign_in
      undeclare_pro_connect

      delete provider_space_session_path

      expect(response).to redirect_to(provider_space_root_path)
      expect(session[:provider_agent]).to be_nil
    end

    it 'closes the space, and ends the ProConnect session' do
      sign_in

      delete provider_space_session_path

      expect(response.headers['Location']).to start_with(ProConnectStubs::END_SESSION_ENDPOINT)
      expect(session[:provider_agent]).to be_nil
      expect(cookies[:provider_space_pro_connect_id_token]).to be_blank
      state = URI.decode_www_form(URI.parse(response.headers['Location']).query).to_h.fetch('state')
      get provider_space_pro_connect_logout_callback_path, params: { state: }
      expect(response).to redirect_to(provider_space_root_path)
      follow_redirect!
      expect(text).to include('Vous êtes déconnecté.')
    end
  end
end
