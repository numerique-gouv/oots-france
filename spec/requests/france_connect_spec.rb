require 'rails_helper'

# The three addresses declared to FranceConnect+. What they must prove is not
# what they display but that they answer at all, and answer to a caller holding
# no session: FranceConnect+ fetches the key set as any anonymous client would,
# and returns a user to the two pages before this application knows them.
RSpec.describe 'The addresses the demonstration procedure declares to FranceConnect+' do
  let(:rsa) { OpenSSL::PKey::RSA.generate(2048) }
  let(:jwk) { JWT::JWK.new(rsa).export(include_private: true).transform_keys(&:to_s) }

  before { allow(Settings).to receive(:france_connect_private_key_jwk).and_return(jwk) }

  describe 'GET /demo/franceconnect/cles_publiques' do
    it 'serves the key set as JSON, to a caller with no session' do
      get '/demo/franceconnect/cles_publiques'

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq('application/json')
    end

    # The point of the route: FranceConnect+ encrypts an ID Token for what it
    # reads here, and this application must be able to open it.
    it 'serves a key FranceConnect+ can actually encrypt for' do
      get '/demo/franceconnect/cles_publiques'

      published = JWT::JWK.new(response.parsed_body['keys'].first)
      encrypted = JWE.encrypt('secret', published.verify_key, alg: 'RSA-OAEP-256', enc: 'A256GCM')

      expect(JWE.decrypt(encrypted, rsa)).to eq('secret')
    end

    it 'never serves a private member' do
      get '/demo/franceconnect/cles_publiques'

      expect(response.parsed_body['keys'].first.keys).not_to include(*PublicKeySet::SECRET_MEMBERS)
      expect(response.body).not_to include(jwk['d'])
    end

    # Two correspondents, two keys: FranceConnect+ must never be handed the key
    # a French service provider encrypts the beneficiary token for. Nothing but
    # this comparison would notice the two routes drifting onto one key.
    it 'publishes a different key from the one the beneficiary token uses' do
      allow(Settings).to receive(:private_key_jwk)
        .and_return(JWT::JWK.new(OpenSSL::PKey::RSA.generate(2048)).export(include_private: true)
          .transform_keys(&:to_s))

      get '/demo/franceconnect/cles_publiques'
      procedure_key = response.parsed_body['keys'].first

      get '/auth/public_keys'

      expect(response.parsed_body['keys'].first['kid']).not_to eq(procedure_key['kid'])
    end
  end

  # FranceConnect+ requires a declared address to answer, and returns a user to
  # both of them before this application knows who they are.
  describe 'GET /demo/franceconnect/retour_connexion' do
    before { sign_in }

    # What the operator actually reads once the redirection has been followed:
    # the alert of the demonstration's home page, title and reason together.
    def alert = response.parsed_body.css('.fr-alert').text.squish

    # A departure, and the `state` it drew: the return is then one this session
    # accounts for, and the refusal under test is the one the endpoint answers
    # rather than the guard in front of it.
    def departure_of_a_real_identification
      stub_code_list
      stub_demonstration_requirements
      depart_from_demo_home(stub_france_connect)
    end

    it 'holds the identity and hands the operator to the form' do
      identify_demo_user

      expect(response).to redirect_to(admin_demo_documents_path(version: 'v2.0', procedure: 'T1'))
      expect(held_demo_identity).to include(family_name: 'Sørensen')
    end

    # Personal data and a signed token: neither readable by a script, nor sent
    # along by a request another site makes.
    it 'writes both cookies of the identity unreadable to a script and held back from other sites' do
      identify_demo_user

      %w[demo_identity demo_id_token].each do |name|
        expect(written_cookie(name)).to match(/; httponly/i).and match(/; samesite=lax/i)
      end
    end

    # CA5: the return is addressed to the FranceConnect+ the departure was made
    # on, all the way through — the code exchanged there, the UserInfo read
    # there, the `iss` checked against that issuer.
    it 'exchanges the code and reads the UserInfo where the departure was made, and nowhere else' do
      identify_demo_user(instance: real_france_connect)

      expect(response).to redirect_to(admin_demo_documents_path(version: 'v2.0', procedure: 'T1'))
      expect(a_request(:post, "#{FranceConnectStubs::REAL_ISSUER}/token")).to have_been_made
      expect(a_request(:get, "#{FranceConnectStubs::REAL_ISSUER}/userinfo")).to have_been_made
      expect(a_request(:post, FranceConnectStubs::TOKEN_ENDPOINT)).not_to have_been_made
      expect(a_request(:get, FranceConnectStubs::USERINFO_ENDPOINT)).not_to have_been_made
    end

    # L'autre sens, les deux déclarés : ce que la carte du faux ouvre ne peut pas
    # plus atteindre le vrai que l'inverse.
    it 'exchanges and reads the UserInfo on the fake when the departure was made there, the real declared too' do
      stub_real_france_connect
      identify_demo_user

      expect(response).to redirect_to(admin_demo_documents_path(version: 'v2.0', procedure: 'T1'))
      expect(a_request(:post, FranceConnectStubs::TOKEN_ENDPOINT)).to have_been_made
      expect(a_request(:get, FranceConnectStubs::USERINFO_ENDPOINT)).to have_been_made
      expect(a_request(:post, "#{FranceConnectStubs::REAL_ISSUER}/token")).not_to have_been_made
      expect(a_request(:get, "#{FranceConnectStubs::REAL_ISSUER}/userinfo")).not_to have_been_made
    end

    it 'holds which FranceConnect+ attested the identity, so the sign-out knows whose session to end' do
      identify_demo_user(instance: real_france_connect)

      expect(held_demo_identity).to include(france_connect: 'real')
    end

    # The issuer is compared to the one this departure was made on, never to
    # whichever of the two the token names: an ID Token from the other portal
    # attests an authentication nobody here asked for.
    it 'refuses an ID Token bearing the issuer of the other FranceConnect+' do
      stub_code_list
      stub_demonstration_requirements
      identify_demo_user(instance: real_france_connect, iss: FranceConnectStubs::ISSUER)

      expect(response).to redirect_to(admin_demo_home_path(version: 'v2.0', procedure: 'T1'))
      expect(held_demo_identity).to be_nil
    end

    # Et symétriquement : l'issuer attendu est celui du départ, quel qu'il soit.
    it 'refuses an ID Token bearing the issuer of the real one when the departure was made on the fake' do
      stub_code_list
      stub_demonstration_requirements
      stub_real_france_connect
      identify_demo_user(iss: FranceConnectStubs::REAL_ISSUER)

      expect(response).to redirect_to(admin_demo_home_path(version: 'v2.0', procedure: 'T1'))
      expect(held_demo_identity).to be_nil
    end

    # A session written when the deployment still declared that FranceConnect+,
    # or a departure forged: there is no correspondent to present the code to,
    # and choosing one would be choosing for the session.
    it 'refuses a return whose departure named a FranceConnect+ no longer declared' do
      stub_code_list
      stub_demonstration_requirements
      departure = depart_from_demo_home(stub_real_france_connect)
      undeclare_france_connect('real')

      get '/demo/franceconnect/retour_connexion', params: { code: 'un-code', state: departure.fetch('state') }

      expect(response).to redirect_to(admin_demo_home_path(version: 'v2.0', procedure: 'T1'))
      expect(a_request(:post, "#{FranceConnectStubs::REAL_ISSUER}/token")).not_to have_been_made
      expect(held_demo_identity).to be_nil
    end

    # An authorization code is single use: leaving in the history a page that
    # carries one invites replaying it, so nothing is ever rendered here.
    it 'redirects rather than renders, whichever way it goes' do
      stub_code_list
      stub_france_connect

      get '/demo/franceconnect/retour_connexion', params: { error: 'access_denied' }

      expect(response).to redirect_to(admin_demo_root_path)
    end

    # The return addresses name no line and no procedure: the departure kept
    # those of the sign-in page it left from, and the journey plays them.
    describe 'the line and the procedure of the journey' do
      it 'opens the journey in the line and the procedure the departure left from, and hands over to its documents page' do
        identify_demo_user(version: 'v1.2', procedure: '00')

        expect(response).to redirect_to(admin_demo_documents_path(version: 'v1.2', procedure: '00'))
        expect(Demo::Journey.from_session(session[:demo_journey]))
          .to have_attributes(specification: EdmSpecification::V1_2, procedure_code: '00')
      end

      # A departure written before the line was kept: nothing to open a journey
      # in, and the operator is told rather than silently sent back.
      it 'opens no journey, and says why, when the departure kept no line' do
        allow(EdmSpecification).to receive(:from_segment).and_return(nil)

        identify_demo_user

        expect(response).to redirect_to(admin_demo_root_path)
        expect(session[:demo_journey]).to be_nil
        follow_redirect!
        expect(alert).to include("L'identification par FranceConnect+ n'a pas abouti", 'La version ou la démarche')
      end

      it 'opens no journey, and says why, when the departure kept no admitted procedure' do
        instance = stub_france_connect
        departure = depart_from_demo_home(instance)
        stub_france_connect_tokens(granted_id_token(instance, departure, {}), issuer: instance.issuer)
        stub_const('ProcedureCode::ADMITTED', [])

        get '/demo/franceconnect/retour_connexion', params: { code: 'un-code', state: departure.fetch('state') }

        expect(response).to redirect_to(admin_demo_root_path)
        expect(session[:demo_journey]).to be_nil
      end

      it 'brings a refusal back to the sign-in page of that line and that procedure, with its reason and its buttons' do
        stub_code_list
        stub_demonstration_requirements
        departure = depart_from_demo_home(stub_france_connect, version: 'v1.2', procedure: '00')

        get '/demo/franceconnect/retour_connexion',
          params: { error: 'access_denied', error_description: 'refusé', state: departure.fetch('state') }

        expect(response).to redirect_to(admin_demo_home_path(version: 'v1.2', procedure: '00'))
        follow_redirect!
        expect(alert).to include("L'identification par FranceConnect+ n'a pas abouti", 'access_denied')
        expect(response.parsed_body.css('main button.fr-btn')).not_to be_empty
      end
    end

    it 'relays the refusal FranceConnect+ came back with, and holds nothing' do
      departure = departure_of_a_real_identification

      get '/demo/franceconnect/retour_connexion',
        params: { error: 'invalid_acr', error_description: 'acr_value is not valid', state: departure.fetch('state') }
      follow_redirect!

      expect(response.parsed_body.css('.fr-alert').text).to include('invalid_acr', 'acr_value is not valid')
      expect(held_demo_identity).to be_nil
    end

    # The alert adds no punctuation of its own, so a sentence of this repository
    # carries its full stop in its translation and a text the portal sent
    # carries none.
    describe 'the full stop of the reason shown' do
      let!(:departure) { departure_of_a_real_identification }

      it 'ends a refusal the portal did not explain with a single full stop' do
        get '/demo/franceconnect/retour_connexion', params: { error: 'access_denied', state: departure.fetch('state') }
        follow_redirect!

        expect(alert).to include("FranceConnect+ a refusé l'identification (access_denied) : sans autre explication.")
        expect(alert).not_to include('explication..')
      end

      it 'adds nothing behind the explanation the portal sent' do
        get '/demo/franceconnect/retour_connexion',
          params: { error: 'access_denied', error_description: 'User cancelled', state: departure.fetch('state') }
        follow_redirect!

        expect(alert).to end_with('User cancelled')
      end

      it 'shows a sentence of this repository with the one full stop it carries' do
        get '/demo/franceconnect/retour_connexion', params: { code: 'un-code', state: 'un-etat-invente' }
        follow_redirect!

        expect(alert).to end_with('Ce retour ne correspond à aucune identification demandée depuis ce navigateur.')
      end
    end

    # What the sandbox answered on 2026-09-17, and what nothing read: the
    # operator must find it on the screen and in the log, the flash being
    # unreadable after the fact.
    describe 'a refusal FranceConnect+ motivates on /token' do
      let(:refusal) do
        { error: 'invalid_client_metadata',
          error_description: 'client JSON Web Key Set failed to be refreshed (fetch failed)',
          error_uri: 'https://docs.partenaires.franceconnect.gouv.fr/fs/fs-technique/fs-technique-erreurs/' \
                     '?code=Y044D511&id=4074082d-7095-4067-99d7-ebb795041b72' }
      end

      before do
        allow(Rails.logger).to receive(:warn)
        departure = departure_of_a_real_identification

        stub_request(:post, FranceConnectStubs::TOKEN_ENDPOINT)
          .to_return(status: 400, body: refusal.to_json)

        get '/demo/franceconnect/retour_connexion', params: { code: 'un-code', state: departure.fetch('state') }
      end

      it 'shows the status, the error, the description and the address, and holds nothing' do
        follow_redirect!

        expect(alert).to include('400', 'invalid_client_metadata',
          'client JSON Web Key Set failed to be refreshed (fetch failed)',
          'Y044D511', '4074082d-7095-4067-99d7-ebb795041b72')
        expect(held_demo_identity).to be_nil
      end

      it 'ends on the address FranceConnect+ gave, with no full stop added behind it' do
        follow_redirect!

        expect(alert).to end_with('id=4074082d-7095-4067-99d7-ebb795041b72')
      end

      it 'journalises the same reason' do
        expect(Rails.logger).to have_received(:warn).with(/invalid_client_metadata.*Y044D511/)
      end
    end

    # RFC 6749 §5.2 makes only `error` mandatory: the fields not answered leave
    # no label behind, and no full stop is added behind the code.
    it 'shows a refusal on /token that answers only an error code, with no empty label nor doubled full stop' do
      departure = departure_of_a_real_identification

      stub_request(:post, FranceConnectStubs::TOKEN_ENDPOINT)
        .to_return(status: 400, body: { error: 'invalid_grant' }.to_json)

      get '/demo/franceconnect/retour_connexion', params: { code: 'un-code', state: departure.fetch('state') }
      follow_redirect!

      expect(alert).to end_with('invalid_grant')
      expect(alert).not_to include('—', 'voir')
    end

    # `/userinfo` refuses a token it does not know the same way, and the fake
    # FranceConnect+ of the end-to-end suite answers exactly this.
    it 'relays a refusal motivated on /userinfo' do
      departure = departure_of_a_real_identification

      stub_france_connect_tokens(france_connect_id_token_claims(nonce: departure.fetch('nonce')))
      stub_request(:get, FranceConnectStubs::USERINFO_ENDPOINT)
        .to_return(status: 401, body: { error: 'invalid_token' }.to_json)

      get '/demo/franceconnect/retour_connexion', params: { code: 'un-code', state: departure.fetch('state') }
      follow_redirect!

      expect(alert).to include('401', 'invalid_token')
    end

    # A gateway between the two: nothing of RFC 6749 §5.2 to read, and the
    # status and the address are what the reason falls back on.
    it 'names the status and the address when the refusal is motivated by nothing' do
      departure = departure_of_a_real_identification

      stub_request(:post, FranceConnectStubs::TOKEN_ENDPOINT)
        .to_return(status: 502, body: '<html><body>Bad Gateway</body></html>')

      get '/demo/franceconnect/retour_connexion', params: { code: 'un-code', state: departure.fetch('state') }

      expect(response).to redirect_to(admin_demo_home_path(version: 'v2.0', procedure: 'T1'))
      follow_redirect!
      expect(alert).to include('502', FranceConnectStubs::TOKEN_ENDPOINT)
    end

    # The authorization code lives thirty seconds and is single use, and the
    # request log writes the query string in clear: `state` is what the support
    # of FranceConnect asks for, the code is what nobody may read back.
    describe 'what the request log keeps of the return address' do
      it 'filters the authorization code and leaves the state readable' do
        stub_code_list
        stub_france_connect

        get '/demo/franceconnect/retour_connexion', params: { code: 'un-code-a-usage-unique', state: 'un-etat' }

        expect(request.filtered_path).to include('code=[FILTERED]', 'state=un-etat')
        expect(request.filtered_path).not_to include('un-code-a-usage-unique')
      end
    end

    # No session of this application asked for it: a code replayed from a
    # history, or one obtained elsewhere.
    it 'refuses a return no departure of this session accounts for' do
      stub_code_list
      stub_france_connect

      get '/demo/franceconnect/retour_connexion', params: { code: 'un-code', state: 'un-etat-invente' }

      expect(response).to redirect_to(admin_demo_root_path)
      expect(held_demo_identity).to be_nil
    end

    # A code replayed once the identification it served has succeeded, on a
    # session holding the identity and its journey: the refusal is said, and
    # what the browser held is left as it was.
    describe 'a return replayed after an identification that succeeded' do
      before do
        stub_code_list
        stub_demonstration_requirements
        stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fi')
        stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_data_services_fi')
        identify_long_demo_user
      end

      def documents_path = admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      def expect_refused_and_intact(landing)
        journey = session[:demo_journey]

        expect_refused_on(landing)
        expect_still_walking(journey)
      end

      def expect_still_walking(journey)
        expect(held_demo_identity).to include(family_name: FranceConnectStubs::LONG_USERINFO.fetch('family_name'))
        expect(session[:demo_journey]).to eq(journey)
        expect_documents_naming_the_user
      end

      def expect_documents_naming_the_user
        get documents_path
        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.text).to include(FranceConnectStubs::LONG_USERINFO.fetch('family_name'))
      end

      def expect_refused_on(landing)
        expect(response).to redirect_to(landing)
        follow_redirect!
        expect(alert).to include("L'identification par FranceConnect+ n'a pas abouti",
          'Ce retour ne correspond à aucune identification demandée depuis ce navigateur.')
        expect(alert).not_to include('—', 'voir', '..')
      end

      it 'refuses it on the home page of the demonstration when no departure is left' do
        get '/demo/franceconnect/retour_connexion', params: { code: 'un-code', state: 'un-etat-invente' }

        expect_refused_and_intact(admin_demo_root_path)
      end

      it 'refuses it on the sign-in page the departure left from when one is still held' do
        depart_from_demo_home(stub_france_connect)

        get '/demo/franceconnect/retour_connexion', params: { code: 'un-code', state: 'un-autre-etat' }

        expect_refused_and_intact(admin_demo_home_path(version: 'v2.0', procedure: 'T1'))
        expect(session[:france_connect]).to be_present
      end
    end

    # Anyone can write a link to this address carrying an `error`: what it
    # announces is relayed only once the `state` says the return is the
    # departure's, and a link that is not leaves the departure to the real
    # return (RFC 6749 §10.12).
    describe 'a refusal announced by a link no departure accounts for' do
      let(:forged) { { error: 'x', error_description: "Texte forgé\nfausse ligne" } }

      def refused_lines
        lines = []
        allow(Rails.logger).to receive(:warn).and_wrap_original do |original, line|
          lines << line
          original.call(line)
        end
        yield
        lines
      end

      def expect_refused_for_the_state
        follow_redirect!
        expect(alert).to include('Ce retour ne correspond à aucune identification demandée depuis ce navigateur.')
        expect(alert).not_to include('Texte forgé')
      end

      it 'is refused for the state alone when this browser kept no departure' do
        stub_code_list
        stub_france_connect

        lines = refused_lines { get '/demo/franceconnect/retour_connexion', params: forged }

        expect_refused_for_the_state
        expect(lines.join).not_to include('Texte forgé')
      end

      it 'is refused for the state alone when it carries the state of another departure' do
        departure_of_a_real_identification

        lines = refused_lines { get '/demo/franceconnect/retour_connexion', params: forged.merge(state: 'un-autre-etat') }

        expect_refused_for_the_state
        expect(lines.join).not_to include('Texte forgé')
      end

      it 'leaves the departure to the real return that follows it' do
        stub_code_list
        stub_demonstration_requirements
        instance = stub_france_connect
        departure = depart_from_demo_home(instance)
        stub_france_connect_tokens(granted_id_token(instance, departure, {}), issuer: instance.issuer)

        get '/demo/franceconnect/retour_connexion', params: forged.merge(state: 'un-autre-etat')
        get '/demo/franceconnect/retour_connexion', params: { code: 'un-code', state: departure.fetch('state') }

        expect(response).to redirect_to(admin_demo_documents_path(version: 'v2.0', procedure: 'T1'))
        expect(held_demo_identity).to be_present
      end

      it 'writes the refusal the real return announces on one line of the log' do
        departure = departure_of_a_real_identification

        lines = refused_lines do
          get '/demo/franceconnect/retour_connexion',
            params: { error: 'access_denied', error_description: "User\ncancelled", state: departure.fetch('state') }
        end

        expect(lines.sole).to include('access_denied', 'User\\ncancelled').and(satisfy { |line| line.exclude?("\n") })
        follow_redirect!
        expect(alert).to include("FranceConnect+ a refusé l'identification (access_denied)")
      end
    end
  end

  # A page, where the other return is a redirection: the user arrives with no
  # session left on either side, and there is nothing to send them on to.
  describe 'GET /demo/franceconnect/retour_deconnexion' do
    it 'answers with a page, to a caller with no session' do
      get '/demo/franceconnect/retour_deconnexion'

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq('text/html')
    end

    it 'names what the page is for after a sign-out' do
      get '/demo/franceconnect/retour_deconnexion'

      expect(response.body).to include(I18n.t('france_connect.logout_callback.title'))
    end

    # CA4: where the sign-out of a demonstration identity lands, in the
    # language chosen before it.
    it 'is read in the language the user chose' do
      cookies[:locale] = 'en'
      get '/demo/franceconnect/retour_deconnexion'

      expect(response.parsed_body.at_css('html')['lang']).to eq('en')
      expect(response.body).to include(I18n.t('france_connect.logout_callback.title', locale: :en))
    end

    # RG10: the `state` is what says this arrival answers a sign-out this
    # browser asked for. Without it the page still answers — FranceConnect+
    # requires a declared address to — but it attests nothing.
    it 'says it attests nothing when the state answers no sign-out of this browser' do
      get '/demo/franceconnect/retour_deconnexion', params: { state: 'un-etat-invente' }

      expect(response.parsed_body.css('main').text).to include('ne confirme donc aucune déconnexion')
    end

    describe 'the way back it offers' do
      def back = response.parsed_body.at_css('main a.fr-btn')['href']

      it 'leads a visitor without a session to the public entrance, not to a login' do
        stub_france_connect
        get '/demo/franceconnect/retour_deconnexion'

        expect(back).to eq(demonstration_root_path)
      end

      it 'leads a signed-in administrator to the console' do
        sign_in_as_administrator
        get '/demo/franceconnect/retour_deconnexion'

        expect(back).to eq(admin_demo_root_path)
      end

      it 'leads a visitor to the front page where the public entrance is closed' do
        allow(Settings).to receive(:france_connect_instances).and_return([])
        get '/demo/franceconnect/retour_deconnexion'

        expect(back).to eq('/')
      end
    end
  end
end
