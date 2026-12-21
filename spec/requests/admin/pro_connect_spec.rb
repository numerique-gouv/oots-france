require 'rails_helper'

RSpec.describe 'Admin::ProConnect' do
  def location_parameters = URI.decode_www_form(URI.parse(response.headers['Location']).query).to_h

  def failed_page
    follow_redirect!

    response.parsed_body.text.squish
  end

  describe 'GET /admin/proconnect/retour_connexion' do
    # The `reset_session` of a sign-in takes the demonstration identity with the
    # session: an identity outliving it would carry one agent's walk over.
    describe 'the demonstration identity the browser held' do
      before do
        sign_in
        identify_demo_user
      end

      it 'is forgotten by a sign-in admitted' do
        return_from_pro_connect

        expect(response).to redirect_to(admin_root_path)
        expect(demo_identity_cookies).to be_empty
      end

      it 'is forgotten by a sign-in refused' do
        return_from_pro_connect(email: 'agent@exemple.fr')

        expect(demo_identity_cookies).to be_empty
      end
    end

    # The departure and the verdicts of the preview space go with the session
    # too: a recognition outliving a sign-in would pass to the next agent.
    it 'forgets what the preview space recognised of the browser' do
      sign_in
      identify_in_preview_space(preview_address(create(:preview_session)))
      get preview_address(create(:preview_session))
      expect(cookies.to_hash.slice('preview_identification', 'preview_verdicts').compact_blank.size).to eq(2)

      return_from_pro_connect

      expect(cookies.to_hash.slice('preview_identification', 'preview_verdicts').compact_blank).to be_empty
    end

    # CA3: the space opens, in a session whose identifier changed.
    it 'opens the space to an agent of an admitted domain, in a renewed session' do
      get new_admin_session_path
      before = session.id

      return_from_pro_connect

      expect(response).to redirect_to(admin_root_path)
      expect(session.id).not_to eq(before)
      expect(session[:agent_email]).to eq(ProConnectStubs::AGENT_EMAIL)
      expect(cookies[:pro_connect_id_token]).to be_present
      follow_redirect!
      expect(response).to have_http_status(:ok)
    end

    it 'presents the code with the credentials in the body' do
      return_from_pro_connect

      expect(a_request(:post, ProConnectStubs::TOKEN_ENDPOINT).with(body: hash_including(
        'grant_type' => 'authorization_code', 'code' => 'un-code',
        'client_id' => ProConnectStubs::CLIENT_ID, 'client_secret' => ProConnectStubs::CLIENT_SECRET,
      ))).to have_been_made
    end

    # CA5: the case of the address does not matter.
    it 'admits an address whose domain differs only by its case' do
      return_from_pro_connect(email: 'Agent@NUMERIQUE.gouv.fr')

      expect(response).to redirect_to(admin_root_path)
    end

    # CA4: nothing opens, ProConnect's session is ended, and the login page
    # names the address.
    context 'when the agent is outside the admitted domains' do
      before { return_from_pro_connect(email: 'agent@exemple.fr') }

      it 'ends the ProConnect session, with the hint and a state' do
        expect(response.headers['Location']).to start_with(ProConnectStubs::END_SESSION_ENDPOINT)
        expect(location_parameters.fetch('id_token_hint').split('.').size).to eq(3)
      end

      it 'names the address on the login page once ProConnect brings the agent back' do
        get admin_pro_connect_logout_callback_path, params: { state: location_parameters.fetch('state') }

        expect(response).to redirect_to(new_admin_session_path)
        expect(failed_page).to include(
          "L'administration est réservée aux adresses en @numerique.gouv.fr et aux adresses que l'équipe " \
          'OOTS-France a invitées : vous vous êtes identifié avec « agent@exemple.fr ». ' \
          "Identifiez-vous de nouveau avec une adresse admise, ou demandez à l'équipe d'être invité.",
        )
        expect(response.body).not_to include('Vous êtes déconnecté.')
      end

      it 'says it once, and leaves the space closed' do
        get admin_pro_connect_logout_callback_path, params: { state: location_parameters.fetch('state') }
        get new_admin_session_path
        get new_admin_session_path

        expect(response.body).not_to include('agent@exemple.fr')
        get admin_root_path
        expect(response).to redirect_to(new_admin_session_path)
      end
    end

    context 'when the agent is invited' do
      before { Guest.invite('partenaire@exemple.fr') }

      it 'opens the space, and not the journal' do
        return_from_pro_connect(email: 'partenaire@exemple.fr')

        expect(response).to redirect_to(admin_root_path)
        get admin_journal_root_path
        expect(response).to redirect_to(admin_restricted_access_path)
      end

      it 'opens the journal once the address is also appointed' do
        Administrator.appoint('partenaire@exemple.fr')
        return_from_pro_connect(email: 'partenaire@exemple.fr')

        get admin_journal_root_path
        expect(response).to have_http_status(:ok)
      end

      it 'sends a withdrawn guest to the login page at the next page, without ending the ProConnect session' do
        return_from_pro_connect(email: 'partenaire@exemple.fr')
        Guest.withdraw('partenaire@exemple.fr')

        get admin_root_path

        expect(response).to redirect_to(new_admin_session_path)
        follow_redirect!
        expect(response.body).to include('Cette page demande une connexion.')
      end

      it 'turns a withdrawn guest away when they identify again' do
        Guest.withdraw('partenaire@exemple.fr')
        return_from_pro_connect(email: 'partenaire@exemple.fr')

        expect(response.headers['Location']).to start_with(ProConnectStubs::END_SESSION_ENDPOINT)
      end
    end

    it 'refuses a subdomain the list does not name, and logs its domain' do
      allow(Rails.logger).to receive(:warn)
      return_from_pro_connect(email: 'agent@sous.numerique.gouv.fr')

      expect(response.headers['Location']).to start_with(ProConnectStubs::END_SESSION_ENDPOINT)
      expect(Rails.logger).to have_received(:warn).with(/domaine de l'adresse : sous\.numerique\.gouv\.fr/)
    end

    # The application log keeps the domain of a refused address, never the
    # address.
    describe 'the log line of a refusal' do
      def refusal_lines(email)
        lines = []
        allow(Rails.logger).to receive(:warn) { lines << it }
        return_from_pro_connect(email:)

        lines
      end

      # CA1
      it 'gives the domain in lower case, and the address nowhere' do
        lines = refusal_lines('Agent@Exemple.FR')

        expect(lines).to include(
          "Utilisateur ProConnect refusé, ni dans un domaine admis ni invité, domaine de l'adresse : exemple.fr",
        )
        expect(lines.join).not_to match(/agent@exemple\.fr/i)
      end

      # CA4
      it 'says the domain is absent rather than write what has none' do
        %w[sans-arobase agent@].each do |email|
          lines = refusal_lines(email)

          expect(lines).to include(
            "Utilisateur ProConnect refusé, ni dans un domaine admis ni invité, domaine de l'adresse : absent",
          )
          expect(lines.join).not_to include(email)
        end
      end
    end

    # CA6: every return that does not verify opens nothing, says one sentence,
    # and logs the reason.
    context 'when the return does not verify' do
      before { allow(Rails.logger).to receive(:warn) }

      def expect_refused(reason)
        expect(failed_page).to include("La connexion par ProConnect n'a pas abouti. Réessayez.")
        expect(Rails.logger).to have_received(:warn).with(reason)
        expect(session[:agent_email]).to be_nil
      end

      it 'refuses a state that is not the departure one' do
        return_from_pro_connect(state: 'un-autre-state-que-celui-du-depart')

        expect_refused(/state du retour de ProConnect/)
      end

      it 'refuses a nonce that is not the departure one' do
        return_from_pro_connect(nonce: 'un-autre-nonce')

        expect_refused(/nonce/)
      end

      it 'refuses an ID Token signed with another key' do
        stub_pro_connect
        departure = depart_for_pro_connect
        stub_pro_connect_tokens(signed_by_pro_connect(pro_connect_id_token_claims(nonce: departure.fetch('nonce')),
          key: OpenSSL::PKey::RSA.generate(2048)))

        get admin_pro_connect_login_callback_path, params: { code: 'un-code', state: departure.fetch('state') }

        expect_refused(/Signature ProConnect invalide/)
      end

      # The `client_secret` is shared with ProConnect: a token signed with it
      # proves only that someone holds it.
      it 'refuses an ID Token signed in HS256 with the client secret' do
        stub_pro_connect
        departure = depart_for_pro_connect
        stub_pro_connect_tokens(signed_by_pro_connect(pro_connect_id_token_claims(nonce: departure.fetch('nonce')),
          key: ProConnectStubs::CLIENT_SECRET, algorithm: 'HS256'))

        get admin_pro_connect_login_callback_path, params: { code: 'un-code', state: departure.fetch('state') }

        expect_refused(/Signature ProConnect invalide/)
      end

      it 'refuses a return carrying an error in place of a code' do
        stub_pro_connect
        departure = depart_for_pro_connect

        get admin_pro_connect_login_callback_path,
          params: { error: 'access_denied', error_description: 'refus', state: departure.fetch('state') }

        expect_refused(/access_denied/)
      end

      it 'reads no announced error before the state is checked' do
        stub_pro_connect
        depart_for_pro_connect

        get admin_pro_connect_login_callback_path, params: { error: 'access_denied', state: 'x' * 32 }

        expect_refused(/state du retour de ProConnect/)
        expect(Rails.logger).not_to have_received(:warn).with(/access_denied/)
      end

      it 'refuses a return that carries no state, before presenting its code' do
        stub_pro_connect

        get admin_pro_connect_login_callback_path, params: { code: 'un-code' }

        expect_refused(/state du retour de ProConnect/)
        expect(a_request(:post, ProConnectStubs::TOKEN_ENDPOINT)).not_to have_been_made
      end

      it 'refuses a UserInfo that speaks of another agent' do
        stub_pro_connect
        stub_pro_connect_userinfo({ 'sub' => 'un-autre', 'email' => ProConnectStubs::AGENT_EMAIL })
        departure = depart_for_pro_connect
        stub_pro_connect_tokens(signed_by_pro_connect(pro_connect_id_token_claims(nonce: departure.fetch('nonce'))))

        get admin_pro_connect_login_callback_path, params: { code: 'un-code', state: departure.fetch('state') }

        expect_refused(/même utilisateur ProConnect/)
      end

      it 'refuses a return nothing departed for' do
        stub_pro_connect

        get admin_pro_connect_login_callback_path, params: { code: 'un-code', state: 'x' * 32 }

        expect_refused(/state/)
      end
    end
  end
end
