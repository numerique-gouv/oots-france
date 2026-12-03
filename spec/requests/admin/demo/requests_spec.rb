require 'rails_helper'

RSpec.describe 'Admin::Demo::Requests' do
  include ActiveSupport::Testing::TimeHelpers

  # The one requirement `eb_requirements_fr` holds, which every click below is
  # about: a page carries one zone per requirement it can name, and the address
  # of each names its own.
  let(:exigence) { '00000000-0000-0000-0000-000000000000' }

  before do
    sign_in
    identify_demo_user
    stub_code_list
    stub_directory_resolution
    stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_fr')
    stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fi')
    stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_data_services_fi')
  end

  describe 'POST /admin/demo/demande' do
    before do
      stub_oots_france_public_keys
      stub_evidence_request
      # The click answers with the zone, which says where the request stands:
      # the state of the exchange it just opened is read back through the same
      # contract, as a service provider's server would read it.
      stub_exchange_state
      # The page requirement 27 is satisfied on: the button only exists once it
      # has been shown what it would ask for.
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
    end

    # CA3: the request goes out through the contract, with the body and the
    # token a French service provider's server would send.
    it 'asks for the evidence through POST /api/v1/demandes, the preview left to its default' do
      post demande_path

      expect(evidence_request_query).to include('codeDemarche' => 'T1', 'codePays' => 'FR')
      expect(evidence_request_query).not_to have_key('previsualisation')
      expect(demand_claims).to include('iss' => '00000000000003', 'aud' => Settings.oots_france_url)
    end

    # OOTS-349: the state is read back under a call token of this
    # entrance, narrowed to the exchange the click opened.
    it 'reads the state back under a call token of the entrance' do
      post demande_path

      expect(state_read_under(Demo::Entrance::CONSOLE.requester_id)).to have_been_made.at_least_once
    end

    # CA4 of OOTS-253: whatever card it comes from, the request names the
    # procedure of the journey, and asks for the requirement whether or not the
    # Evidence Broker ties it to that procedure — the request goes to what the
    # card showed.
    it 'asks under the procedure of the journey, the requirement outside it, and registers the code' do
      post demande_path

      expect(evidence_request_query).to include('codeDemarche' => 'T1', 'exigenceHorsDemarche' => true,
        'idExigence' => requirement_uri(exigence), 'specification' => 'oots-edm:v2.0')
      expect(Demo::Request.last.procedure_code).to eq('T1')
    end

    it 'sends a beneficiary token and never the pseudonym FranceConnect+ handed it' do
      post demande_path

      expect(demand_token).to be_present
      expect(demand_claims.values.join).not_to include(FranceConnectStubs::DANISH_USERINFO.fetch('sub'))
    end

    # A request that left comes back as the zone it was clicked in, waiting: the
    # answer arrives on another connection, and this is the element that will
    # keep asking for it.
    it 'answers the zone of the click, waiting on the exchange the contract opened' do
      post demande_path

      expect(response.headers['Deferred-Fragment']).to eq('1')
      expect(response.parsed_body.at_css('.demo-request__body')['data-polling']).to eq('true')
      expect(response.parsed_body.text).to include('Demande du document en cours')
    end

    # A fragment and not a page: spliced back into the card, a layout would land
    # a second banner, menu and footer inside it.
    it 'answers the zone alone, with nothing of the layout around it' do
      post demande_path

      expect(response.parsed_body.css('header, footer, nav')).to be_empty
    end

    describe 'the conversation of chapter 4.4 §4.3.2' do
      # CA6, first half: « SHOULD be reused for combined flows ».
      it 'reuses the conversation of the first request for the second' do
        post demande_path
        post demande_path

        expect(conversations_asked.uniq.size).to eq(1)
      end

      # Chapter 4.7 §2.5.1: « The initial ConversationId for a conversation MAY
      # be assigned by the Online Procedure Portal or its Intermediary
      # Platform » — the thing named being a conversation and not a message, so
      # the journey names it the instant the authentication opens it and the
      # very first click already carries it. That is what makes two clicks made
      # in the same instant go out under one conversation instead of each
      # finding none and minting its own.
      it 'names the conversation its journey opened, from the very first request' do
        post demande_path

        expect(evidence_request_query['idConversation']).to be_present
      end

      # CA6, second half: « MUST NOT be reused if the user authenticates with a
      # different identity. » The pseudonym FranceConnect+ hands this service
      # provider is what tells one identity from another.
      it 'starts a new conversation when another identity signs in' do
        post demande_path

        # Both halves, because `Demo::CompleteIdentification` refuses an ID
        # Token and a UserInfo response naming two different people.
        autre = "#{'b' * 64}v1"
        identify_demo_user(userinfo: FranceConnectStubs::DANISH_USERINFO.merge('sub' => autre), sub: autre)
        # The new journey starts with no card: the page names them again.
        get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
        post demande_path

        expect(conversations_asked.uniq.size).to eq(2)
      end
    end

    # Requirement 27 of chapter 1 §2 wants the provider and the evidence type
    # named « before any request is made », so what the page showed is filed
    # with the request that left. The procedure's own title is filed beside
    # them and is not one of the two: neither the code list nor the directory
    # names `T1` here, and the button is offered all the same.
    #
    # The requirement joins them: a procedure rests on several, each asked for
    # by its own button, and a row naming the document without the obligation it
    # was asked under would not say which click it answers.
    it 'files what requirement 27 had the page name, and the requirement it named it under' do
      post demande_path

      expect(Demo::Request.last).to have_attributes(
        evidence_type_name: 'Dummy PDF - FI', provider_name: 'Keha v. 2.0', procedure_name: nil,
        requirement_id: "https://sr.acc.oots.tech.ec.europa.eu/requirements/#{exigence}",
        requirement_name: '(TEST) Test Requirement', requirement_language: 'EN',
      )
    end

    # The line the journey plays travels beside the country and the
    # requirement, and the register keeps it with them.
    it 'asks in the line of the journey, and files it' do
      post demande_path

      expect(evidence_request_query).to include('specification' => 'oots-edm:v2.0')
      expect(Demo::Request.last).to have_attributes(specification: EdmSpecification::V2_0, country_code: 'FR')
    end

    # The whole point of `idExigence`: the button of one card asks for that
    # card's requirement, and the contract is told which.
    it 'names the requirement of the card it was clicked in' do
      post demande_path

      expect(evidence_request_query['idExigence'])
        .to eq("https://sr.acc.oots.tech.ec.europa.eu/requirements/#{exigence}")
    end

    # CA9. Three refusals pronounced before any exchange exists, told apart by
    # the status alone, which is all a service provider's server has to go on.
    describe 'a refusal that opens nothing' do
      it 'says what the contract refused, with the message it returned' do
        stub_evidence_request(status: 422, body: { erreur: 'EB:ERR:0001 : requête invalide' }.to_json)

        post demande_path

        expect(response.parsed_body.text).to include('refusée', 'EB:ERR:0001')
      end

      # The contract answered: a directory or the gateway, upstream of it, did
      # not let the request go, and the message it returned says which.
      it 'says the service could not forward the request on a 502, with the message it returned' do
        stub_evidence_request(status: 502, body: { erreur: 'EBMS:0003 : Receiver party could not be found' }.to_json)

        post demande_path

        expect(response.parsed_body.text).to include("n'a pas pu transmettre la demande", 'EBMS:0003 : Receiver party')
        expect(response.parsed_body.text).not_to include("n'a pas pu être joint")
      end

      # The feature switch answers in plain text and not in JSON: the client has
      # to bear that without raising.
      it 'says the querying is locked on a 501' do
        stub_evidence_request(status: 501, body: 'Not Implemented Yet!')

        post demande_path

        expect(response.parsed_body.text).to include('verrouillé')
      end

      it 'names the status of anything else, having no sentence for it' do
        stub_evidence_request(status: 500, body: { erreur: 'Configuration' }.to_json)

        post demande_path

        expect(response.parsed_body.text).to include('500')
      end

      # A refusal opens nothing: no row in the register, and no conversation of
      # its own beside the one the journey carries, which the next request names
      # as the first did. Played on all four statuses, because `refuse` and not
      # the nominal path has to be taken each time — and a lookup table gets one
      # entry wrong at a time.
      [
        [422, { erreur: 'EB:ERR:0001' }.to_json],
        [501, 'Not Implemented Yet!'],
        [502, { erreur: 'Annuaire injoignable' }.to_json],
        [500, { erreur: 'Configuration' }.to_json],
      ].each do |status, body|
        it "opens nothing on a #{status}, and asks again under the same conversation" do
          stub_evidence_request(status:, body:)
          post demande_path

          stub_evidence_request
          post demande_path

          expect(conversations_asked.uniq.size).to eq(1)
          expect(Demo::Request.count).to eq(1)
        end
      end

      # `EvidenceRequestsController` bâtit son `202` sur un `Exchange`, donc il
      # nomme toujours l'échange : un `202` qui n'en nomme aucun est un corps
      # qui n'est pas arrivé entier, et le montrer comme un succès afficherait
      # une requête partie dont rien ne dit laquelle.
      # Éprouvé sur la vraie route et non sur un double du client : ce qui est en
      # question est que le client laisse bien échapper la panne, pas que
      # l'interacteur sache la traiter.
      it 'says the service could not be reached when nothing answers at all' do
        stub_request(:post, "#{Settings.oots_france_url}/api/v1/demandes").to_timeout

        post demande_path

        expect(response.parsed_body.text).to include("n'a pas pu être joint")
      end

      # Le jeu de clés est lu en HTTP avant que la requête parte : une page de
      # maintenance rendue en `200` n'est pas une panne réseau, et n'échappait
      # à aucun rattrapage avant qu'on la nomme.
      it 'says the same when the key set answers something no key can be read from' do
        stub_request(:get, "#{Settings.oots_france_url}/auth/cles_publiques")
          .to_return(body: '<html>maintenance</html>', headers: { 'Content-Type' => 'text/html' })

        post demande_path

        expect(response.parsed_body.text).to include("n'a pas pu être joint")
      end

      it 'refuses an acceptance that names no exchange' do
        stub_evidence_request(status: 202, body: 'une réponse tronquée')

        post demande_path

        expect(response.parsed_body.text).to include('inattendue', '202')
      end

      # A refusal opened no exchange, so there is nothing to wait on: the zone
      # offers the button again rather than asking after an answer nobody is
      # going to send.
      it 'offers the button again rather than waiting on nothing' do
        stub_evidence_request(status: 422, body: { erreur: 'EB:ERR:0001' }.to_json)

        post demande_path

        expect(response.parsed_body.at_css('.demo-request__body')['data-polling']).to eq('false')
        expect(response.parsed_body.text).to include('Redemander le document')
      end
    end
  end

  # The same requirement 27, seen from the page that did open but could name
  # nothing: the session then holds a record with blank names, which is not the
  # same shape as no record at all.
  # Step 16 of chapter 1 §10.1: the user picks, card by card, the member state
  # the evidence is to come from, and the button of that card asks it.
  describe 'POST /admin/demo/demande, on a card resolved in another country' do
    let(:premiere) { 'ffffffff-ffff-ffff-ffff-ffffffffffff' }
    let(:seconde) { '2d21a531-d30e-4e30-9e5e-b53d6aedb30b' }

    before do
      stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_t1_fr')
      stub_oots_france_public_keys
      stub_evidence_request
      stub_exchange_state
      patch admin_demo_pays_path(exigence: premiere, version: 'v2.0', procedure: 'T1'), params: { pays: 'FI' }
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
      post demande_path(premiere)
    end

    # CA4.
    it 'asks the contract in the country chosen on that card, for the requirement of that card' do
      expect(evidence_request_query).to include('codePays' => 'FI', 'idExigence' => requirement_uri(premiere))
    end

    it 'leaves the other card in its own country' do
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      seconde_carte = response.parsed_body.at_css("#exigence-#{seconde}")

      expect(seconde_carte.at_css('select option[selected]')['value']).to eq('FR')
    end

    # CA7: the register keeps the country beside what the card named.
    it 'files the country with the type, the provider and the requirement' do
      expect(Demo::Request.sole).to have_attributes(
        country_code: 'FI', evidence_type_name: 'Dummy PDF - FI', provider_name: 'Keha v. 2.0',
        requirement_id: requirement_uri(premiere),
      )
    end
  end

  describe 'POST /admin/demo/demande, the page having named nothing' do
    before do
      stub_oots_france_public_keys
      stub_evidence_request
      stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_aucun_service_fr')
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
    end

    it 'asks the contract nothing, and sends the user back' do
      post demande_path

      expect(a_request(:post, "#{Settings.oots_france_url}/api/v1/demandes")).not_to have_been_made
      expect(response).to redirect_to(admin_demo_documents_path(version: 'v2.0', procedure: 'T1'))
    end
  end

  # The parameter comes from the client, and the card that would carry it is
  # the only thing that keeps it honest on screen. Requirement 27 of chapter 1
  # §2 makes the two names a condition of the request, so a click naming a
  # requirement the page never named has been shown nothing to confirm — and
  # `named` reads them under that requirement alone, which is what makes this
  # guard load-bearing rather than decorative.
  describe 'POST /admin/demo/demande, naming a requirement the page never offered' do
    before do
      stub_oots_france_public_keys
      stub_evidence_request
      stub_exchange_state
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
    end

    # Never the first requirement that publishes: falling back would ask for a
    # document under a name nobody confirmed.
    it 'asks the contract nothing for a requirement the session has not named' do
      post demande_path('11111111-2222-3333-4444-555555555555')

      expect(a_request(:post, "#{Settings.oots_france_url}/api/v1/demandes")).not_to have_been_made
      expect(response).to redirect_to(admin_demo_documents_path(version: 'v2.0', procedure: 'T1'))
      expect(Demo::Request.count).to eq(0)
    end

    it 'asks the contract nothing when no requirement is named at all' do
      post admin_demo_demande_path(version: 'v2.0', procedure: 'T1')

      expect(a_request(:post, "#{Settings.oots_france_url}/api/v1/demandes")).not_to have_been_made
      expect(response).to redirect_to(admin_demo_documents_path(version: 'v2.0', procedure: 'T1'))
      expect(Demo::Request.count).to eq(0)
    end
  end

  # The same requirement 27, the other way round, and the one case the describe
  # above cannot hold: nothing here opens the page first, so the button has been
  # shown neither name.
  describe 'POST /admin/demo/demande, without the page having named anything' do
    before do
      stub_oots_france_public_keys
      stub_evidence_request
    end

    it 'asks the contract nothing' do
      post demande_path

      expect(a_request(:post, "#{Settings.oots_france_url}/api/v1/demandes")).not_to have_been_made
    end

    it 'sends the user back to the page that names what would be asked' do
      post demande_path

      expect(response).to redirect_to(admin_demo_documents_path(version: 'v2.0', procedure: 'T1'))
    end
  end

  # Identifying starts a journey, and the demonstration is walked over and over:
  # the exchange the session followed belonged to the journey before, and a zone
  # still offering its document would leave the operator nothing to click.
  describe 'walking the journey a second time' do
    before do
      stub_oots_france_public_keys
      stub_evidence_request
      stub_exchange_state
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
      post demande_path
      Demo::Request.sole.receive_evidence!("%PDF-1.4\ndrapeau".b, EvidenceType::PDF)
    end

    it 'offers the button again once the user has identified anew' do
      identify_demo_user
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      expect(response.parsed_body.at_css('.demo-request__body').text).to include('Demander le document')
      expect(response.parsed_body.at_css('.demo-request__body')['data-outcome']).to eq('idle')
      expect(response.parsed_body.css('.demo-request__body a[target="_blank"]')).to be_empty
    end

    # Chapter 4.4 §4.1: « a new unique request MUST be issued » — a second
    # journey is a second exchange, and the register carries both.
    it 'opens a second exchange rather than following the first' do
      identify_demo_user
      stub_evidence_request(body: { echange: 'un-second-echange',
                                    conversation: DemoContractStubs::ACCEPTED_CONVERSATION,
                                    statut: 'pending' }.to_json)
      stub_exchange_state('un-second-echange', statut: 'pending')

      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
      post demande_path

      expect(Demo::Request.pluck(:exchange_id))
        .to contain_exactly(DemoContractStubs::ACCEPTED_EXCHANGE, 'un-second-echange')
    end

    # Chapter 4.4 §4.3.2: the conversation « SHOULD be reused for combined
    # flows », and only « a different identity » forbids it — walking the
    # journey again under the same identity is not one.
    it 'keeps the conversation of the journey before' do
      identify_demo_user
      stub_exchange_state('un-second-echange', statut: 'pending')

      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
      post demande_path

      expect(conversations_asked.uniq.size).to eq(1)
    end
  end

  # L'adresse que la zone redemande toutes les deux secondes tant qu'elle attend.
  # Éprouvée par une vraie requête HTTP, à travers la session et le contrat : un
  # oubli de l'en-tête ou du fragment casserait toute la scrutation sans faire
  # échouer une seule des specs de composant, qui construisent leurs objets à la
  # main.
  describe 'GET /admin/demo/demande' do
    before do
      stub_oots_france_public_keys
      stub_evidence_request
      stub_exchange_state
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
      post demande_path
    end

    it 'answers the zone as a fragment this application wrote, and nothing of the layout' do
      get demande_path

      expect(response).to have_http_status(:ok)
      expect(response.headers['Deferred-Fragment']).to eq('1')
      expect(response.parsed_body.css('header, footer, nav')).to be_empty
    end

    # Le contrat dit que l'échange est en cours et rien n'a été remis : la zone
    # attend, et le dit au contrôleur Stimulus par `data-polling`.
    it 'reads the waiting back from the contract, and declares itself waiting' do
      get demande_path

      expect(response.parsed_body.at_css('.demo-request__body')['data-polling']).to eq('true')
      expect(response.parsed_body.text).to include('Demande du document en cours')
    end

    # Le document remis par le worker règle l'état, quoi que dise le contrat.
    it 'offers the document once it has been filed against the exchange' do
      Demo::Request.sole.receive_evidence!("%PDF-1.4\ndrapeau".b, EvidenceType::PDF)

      get demande_path

      expect(response.parsed_body.at_css('.demo-request__body')['data-outcome']).to eq('delivered')
      expect(response.parsed_body.text).to include('Document récupéré avec succès')
    end

    # Chapitre 2.1 §3.3 : le refus du correspondant est dit à l'usager, avec le
    # code qui nomme lequel.
    it 'says the correspondent refused, with the code it returned' do
      stub_exchange_state(statut: 'failed', codeErreur: 'EDM:ERR:0003')

      get demande_path

      expect(response.parsed_body.at_css('.demo-request__body')['data-outcome']).to eq('failed')
      expect(response.parsed_body.text).to include('EDM:ERR:0003', 'Redemander le document')
    end

    # Le contrat injoignable ne dit rien de l'échange : la zone rapporte la panne
    # là où elle rapporterait un refus, et cesse d'attendre.
    it 'reports an unreachable contract rather than presenting it as an answer' do
      stub_request(:get, %r{/api/v1/demandes/}).to_timeout

      get demande_path

      expect(response.parsed_body.at_css('.demo-request__body')['data-polling']).to eq('false')
      expect(response.parsed_body.text).to include("L'état de la demande n'a pas pu être lu")
      expect(response.parsed_body.text).not_to include('execution expired')
    end

    # The contract refusing to say the state: the zone says it could not read
    # it, and the reason, written for the operator, stays in the log.
    it 'keeps the reason a contract gives for not reading the state out of the zone, and in the log' do
      stub_exchange_state(status: 404, erreur: 'Échange inconnu')
      allow(Rails.logger).to receive(:warn)

      get demande_path

      expect(response.parsed_body.text).to include("L'état de la demande n'a pas pu être lu")
      expect(response.parsed_body.text).not_to include('Échange inconnu')
      expect(Rails.logger).to have_received(:warn).with(include('Échange inconnu'))
    end

    it 'sends an operator holding no identity back to the start' do
      allow(Demo::UserIdentity).to receive(:from_cookie).and_return(nil)

      get demande_path

      expect(response).to redirect_to(admin_demo_root_path)
    end

    # The other half of the same condition, which an identity alone would hide:
    # the guard is declared by the concern this page includes, so nothing here
    # says it applies, and a page that lost it would still pass the example
    # above.
    it 'sends an operator holding no journey back to the start' do
      allow(Demo::Journey).to receive(:from_session).and_return(nil)

      get demande_path

      expect(response).to redirect_to(admin_demo_root_path)
    end
  end

  # Chapter 4.9 §5: the portal recognises the preview the first flow asks for,
  # and presents a departure page to it.
  describe 'GET /admin/demo/demande, the correspondent asking for a preview' do
    let(:confirmation) { "#{Settings.oots_france_url}/api/v1/demandes/#{DemoContractStubs::ACCEPTED_EXCHANGE}/previsualisation" }

    before do
      stub_oots_france_public_keys
      stub_evidence_request
      stub_exchange_state
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
      post demande_path
      stub_exchange_state(statut: 'preview_required', adressePrevisualisation: 'https://ap.example/preview',
        descriptionPrevisualisation: [{ langue: 'DE', texte: 'Vorschau' }, { langue: 'EN', texte: 'Your grant' }])
      stub_preview_confirmation(adressePrevisualisation: 'https://ap.example/preview?t=1')
    end

    # CA2: confirmed once, with a token and the page of the journey's line,
    # on the card the request was made from (OOTS-278 RG6, chapter 4.9 §5).
    it 'confirms the preview with a beneficiary token and the card of the documents page of the journey' do
      get demande_path

      expect(a_request(:post, confirmation).with do |sent|
        sent.headers['Authorization'].to_s.start_with?('Bearer ') &&
          JSON.parse(sent.body)['adresseRetour'] == "#{Settings.oots_france_url}/admin/demo/v2.0/T1/documents#exigence-#{exigence}"
      end).to have_been_made.once
    end

    it 'presents the departure page, the description in English where none is in the language of the page, and the link the confirmation answered' do
      get demande_path

      zone = response.parsed_body
      expect(zone.at_css('.demo-request__body')['data-outcome']).to eq('preview')
      expect(zone.at_css('[lang="EN"]').text).to eq('Your grant')
      expect(zone.at_css('a[href="https://ap.example/preview?t=1"]').text).to include('Prévisualiser et approuver')
    end

    # CA3: a reload says the same thing, and confirms nothing again.
    it 'confirms nothing again when the zone is read again, and still presents the link' do
      get demande_path
      stub_exchange_state(statut: 'pending')

      travel(1.hour) { get demande_path }

      expect(a_request(:post, confirmation)).to have_been_made.once
      expect(response.parsed_body.at_css('.demo-request__body')['data-outcome']).to eq('preview')
    end

    it 'leaves the departure page for the refusal once the second exchange failed' do
      get demande_path
      stub_exchange_state(statut: 'failed', codeErreur: 'EDM:ERR:0004')

      get demande_path

      expect(response.parsed_body.text).to include('Le document ne peut pas être fourni', 'EDM:ERR:0004')
    end

    # CA6.
    it 'says no document was sent, either outcome being possible, and offers to ask again' do
      get demande_path
      stub_exchange_state(statut: 'declined')

      get demande_path

      expect(response.parsed_body.text).to include("Aucun document n'a été envoyé à cette démarche", 'Redemander le document')
    end

    it 'says a confirmation the contract refused, keeps the reason for the log, and confirms nothing more' do
      stub_preview_confirmation(status: 422, erreur: "L'adresse de retour n'est pas une URL absolue.")
      allow(Rails.logger).to receive(:warn)

      get demande_path

      expect(response.parsed_body.text).to include('La prévisualisation a échoué')
      expect(response.parsed_body.text).not_to include("n'est pas une URL absolue")
      expect(Rails.logger).to have_received(:warn).with(include("n'est pas une URL absolue"))
      expect(response.parsed_body.at_css('.demo-request__body')['data-polling']).to eq('false')
    end
  end

  describe 'GET /admin/v1.2/00/demande, the correspondent asking for a preview' do
    before do
      identify_demo_user(version: 'v1.2', procedure: '00')
      stub_directory_signature
      stub_directory_body('dsd', 'dataservices-by-evidencetype', provider_announcing('oots-edm:v1.2'))
      stub_oots_france_public_keys
      stub_evidence_request
      stub_exchange_state(statut: 'preview_required', adressePrevisualisation: 'https://ap.example/preview')
      stub_preview_confirmation
      get admin_demo_documents_path(version: 'v1.2', procedure: '00')
      post admin_demo_demande_path(exigence:, type: named_type(exigence), version: 'v1.2', procedure: '00')
    end

    it 'has the user brought back under the segments of its line and its procedure, on the card' do
      expect(a_request(:post, %r{/previsualisation}).with do |sent|
        JSON.parse(sent.body)['adresseRetour'] ==
          "#{Settings.oots_france_url}/admin/demo/v1.2/00/documents#exigence-#{exigence}"
      end).to have_been_made.once
    end
  end

  # Chapter 4.4 §4.2.2: « When the execution of a procedure for a user requires
  # multiple pieces of evidence, possibly of different types and possibly from
  # different Data Services, different basic flows may be executed sequentially
  # and/or in parallel. » The demonstration procedure rests on two requirements,
  # each with its own card, its own zone and its own request — and the doubled
  # directories serve both, where acceptance serves one this day.
  describe 'two requirements asked for at once' do
    let(:premiere) { 'ffffffff-ffff-ffff-ffff-ffffffffffff' }
    let(:seconde) { '2d21a531-d30e-4e30-9e5e-b53d6aedb30b' }
    let(:second_echange) { 'aaaaaaaa-0000-4000-8000-000000000002' }

    before do
      stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_t1_fr')
      stub_oots_france_public_keys
      stub_evidence_request
      stub_evidence_request_for(seconde, second_echange)
      stub_exchange_state
      stub_exchange_state(second_echange, statut: 'pending')
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')
    end

    # CA6. Chapter 4.4 §4.3.2 gives each identifier its own job: the
    # conversation « MAY span multiple actions, procedures, and evidence
    # exchanges within one user session », where the `ExchangeId` « Identifies
    # one evidence exchange ».
    it 'opens two exchanges under one conversation, neither waiting on the other' do
      post demande_path(premiere)
      post demande_path(seconde)

      expect(Demo::Request.pluck(:exchange_id))
        .to contain_exactly(DemoContractStubs::ACCEPTED_EXCHANGE, second_echange)
      expect(Demo::Request.distinct.pluck(:conversation_id)).to eq([DemoContractStubs::ACCEPTED_CONVERSATION])
      expect(contract_demands.size).to eq(2)
    end

    # CA7. Requirement 27 has the evidence type and the provider named « before
    # any request is made », so a click files what its own card named — the
    # requirement being the one name that tells the two cards apart here, the
    # doubled directories answering both alike.
    it 'files the requirement of the card clicked, and not that of its neighbour' do
      post demande_path(premiere)
      post demande_path(seconde)

      expect(Demo::Request.find_by(exchange_id: second_echange)).to have_attributes(
        requirement_id: requirement_uri(seconde),
        requirement_name: 'Proof of enrolment in academic tertiary education',
        requirement_language: 'EN', evidence_type_name: 'Dummy PDF - FI', provider_name: 'Keha v. 2.0',
      )
      expect(Demo::Request.find_by(exchange_id: DemoContractStubs::ACCEPTED_EXCHANGE).requirement_id)
        .to eq(requirement_uri(premiere))
    end

    it 'names its own requirement to the contract on each click' do
      post demande_path(premiere)
      post demande_path(seconde)

      expect(contract_demands.map { |demand| demand_body(demand)['idExigence'] })
        .to eq([requirement_uri(premiere), requirement_uri(seconde)])
    end

    # CA10. One zone settling says nothing of the others: each reports on the
    # request it follows and on no other.
    it 'settles one zone while the other is still waiting' do
      post demande_path(premiere)
      post demande_path(seconde)
      Demo::Request.find_by(exchange_id: DemoContractStubs::ACCEPTED_EXCHANGE).receive_evidence!(document, EvidenceType::PDF)

      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      zones = response.parsed_body.css('main .demo-request__body')

      expect(zones.first.text).to include('Document récupéré avec succès', 'Ouvrir le document')
      expect(zones.last.text).to include('Demande du document en cours')
      expect(zones.last.text).not_to include('Document récupéré avec succès')
    end

    # CA11. A refusal is the correspondent's answer to one exchange, and the
    # zone of the other has nothing to say about it.
    it 'reports a refusal on the zone it answers, leaving the other untouched' do
      post demande_path(premiere)
      post demande_path(seconde)
      stub_exchange_state(statut: 'failed', codeErreur: 'EDM:ERR:0003')

      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      zones = response.parsed_body.css('main .demo-request__body')

      expect(zones.first.text).to include('EDM:ERR:0003', 'Redemander le document')
      expect(zones.last['data-outcome']).to eq('pending')
      expect(zones.last.text).not_to include('EDM:ERR:0003')
    end

    # CA12, first half. Chapter 1 §4.2: the evidence is « made available to the
    # specific procedure end-user that issued the query for those evidences »,
    # and the requirement says which of that user's queries is meant.
    it 'serves the document of the request the address names' do
      post demande_path(premiere)
      post demande_path(seconde)
      Demo::Request.find_by(exchange_id: DemoContractStubs::ACCEPTED_EXCHANGE).receive_evidence!(document, EvidenceType::PDF)
      Demo::Request.find_by(exchange_id: second_echange).receive_evidence!(autre_document, EvidenceType::PDF)

      get justificatif_path(seconde)

      expect(response.body.b).to eq(autre_document)
    end

    # CA12, second half. Another session followed neither request, so neither
    # the document nor the zone of one is anything it may obtain.
    it 'serves neither document nor zone to a session that followed neither request' do
      post demande_path(premiere)
      Demo::Request.find_by(exchange_id: DemoContractStubs::ACCEPTED_EXCHANGE).receive_evidence!(document, EvidenceType::PDF)

      identify_demo_user

      get justificatif_path(premiere)
      expect(response).to redirect_to(admin_demo_documents_path(version: 'v2.0', procedure: 'T1'))

      get demande_path(premiere)
      expect(response.parsed_body.css('[data-demo-request-block]')).to be_empty
    end

    # CA13. A requirement has one request under way at a time — the zone simply
    # does not offer the button — and asking again after a refusal is « a new
    # unique request » (chapter 4.4 §4.1), with an `ExchangeId` of its own.
    it 'hides the button while its own request runs, and opens a new exchange on the retry' do
      post demande_path(premiere)

      expect(response.parsed_body.at_css('.demo-request__button')).to be_present
      expect(response.parsed_body.at_css('.demo-request__button')['hidden']).to be_truthy

      stub_exchange_state(statut: 'failed', codeErreur: 'EDM:ERR:0003')
      stub_evidence_request_for(premiere, 'aaaaaaaa-0000-4000-8000-000000000003')
      stub_exchange_state('aaaaaaaa-0000-4000-8000-000000000003', statut: 'pending')

      post demande_path(premiere)

      expect(response.parsed_body.at_css('.demo-request__body')['data-polling']).to eq('true')
      expect(conversations_asked.uniq.size).to eq(1)
      expect(Demo::Request.pluck(:exchange_id))
        .to contain_exactly(DemoContractStubs::ACCEPTED_EXCHANGE, 'aaaaaaaa-0000-4000-8000-000000000003')
    end

    # CA14. Chapter 4.4 §4.1 makes a further reference cost « a new unique
    # request », from which this repository infers that re-reading costs
    # nothing: a reload renders each zone where the server says its own request
    # stands, and opens nothing.
    it 'reloads each zone on its own request, asking the contract for nothing more' do
      post demande_path(premiere)
      post demande_path(seconde)
      Demo::Request.find_by(exchange_id: DemoContractStubs::ACCEPTED_EXCHANGE).receive_evidence!(document, EvidenceType::PDF)

      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      zones = response.parsed_body.css('main .demo-request__body')

      expect(zones.pluck('data-outcome')).to eq(%w[delivered pending])
      expect(contract_demands.size).to eq(2)
    end

    # CA15. Identifying starts a journey, and the requests the session followed
    # belonged to the one before. The conversation survives an identity that has
    # not changed — chapter 4.4 §4.3.2 forbids reuse only « if the user
    # authenticates with a different identity ».
    it 'drops every request it followed when the user identifies anew, keeping the conversation' do
      post demande_path(premiere)
      post demande_path(seconde)

      identify_demo_user
      get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

      zones = response.parsed_body.css('main .demo-request__body')

      expect(zones.pluck('data-outcome')).to eq(%w[idle idle])
      expect(zones.map(&:text).join).to include('Demander le document')

      stub_evidence_request_for(premiere, 'aaaaaaaa-0000-4000-8000-000000000004')
      stub_exchange_state('aaaaaaaa-0000-4000-8000-000000000004', statut: 'pending')
      post demande_path(premiere)

      expect(conversations_asked.uniq.size).to eq(1)
    end

    # CA1, CA3. The race itself: the second click leaves before the first answer
    # has come back, so it carries the cookie the browser still holds — the one
    # from before either click. A plain sequence of `POST` never plays it, each
    # one carrying what the previous response wrote.
    describe 'two buttons clicked one upon the other' do
      it 'leaves each zone waiting on the request its own click opened' do
        clicking_at_once(premiere, seconde)

        expect(Demo::Request.pluck(:exchange_id))
          .to contain_exactly(DemoContractStubs::ACCEPTED_EXCHANGE, second_echange)
        expect(Demo::Request.pluck(:requirement_uuid)).to contain_exactly(premiere, seconde)
        expect(response.parsed_body.at_css('.demo-request__body')['data-polling']).to eq('true')
      end

      # Chapter 4.4 §4.3.2: the `ExchangeId` « Identifies one evidence
      # exchange », the conversation « MAY span multiple actions, procedures,
      # and evidence exchanges within one user session ». Neither click found
      # the conversation absent, the journey having named it.
      it 'opens two exchanges under one conversation, and asks the contract twice' do
        clicking_at_once(premiere, seconde)

        expect(Demo::Request.distinct.pluck(:conversation_id)).to eq([DemoContractStubs::ACCEPTED_CONVERSATION])
        expect(conversations_asked.uniq.size).to eq(1)
        expect(contract_demands.size).to eq(2)
      end

      # CA1, second half, and RG6: a reload renders each zone on its own
      # request. Played on the cookie from before either click as well as on the
      # one after them — what the session holds of the journey is the same
      # either way, since a click writes nothing into it.
      it 'reloads both zones on their own request, whichever cookie the browser kept' do
        held = cookies[session_cookie]
        clicking_at_once(premiere, seconde)

        [cookies[session_cookie], held].each do |cookie|
          cookies[session_cookie] = cookie
          get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

          expect(response.parsed_body.css('main .demo-request__body').pluck('data-outcome'))
            .to eq(%w[pending pending])
        end

        # Chapter 4.4 §4.1 makes a further reference cost « a new unique
        # request », from which re-reading costs nothing: neither reload asked
        # the contract for anything beyond the two clicks.
        expect(contract_demands.size).to eq(2)
      end

      # CA2. Chapter 1 §4.2: the evidence is « made available to the specific
      # procedure end-user that issued the query for those evidences », and the
      # requirement says which of that user's queries is meant — the one its own
      # click opened, and not the one whose answer came back last.
      it 'serves each card the document remitted for the exchange its own click opened' do
        clicking_at_once(premiere, seconde)
        Demo::Request.find_by(exchange_id: DemoContractStubs::ACCEPTED_EXCHANGE).receive_evidence!(document, EvidenceType::PDF)
        Demo::Request.find_by(exchange_id: second_echange).receive_evidence!(autre_document, EvidenceType::PDF)

        get justificatif_path(premiere)
        expect(response.body.b).to eq(document)

        get justificatif_path(seconde)
        expect(response.body.b).to eq(autre_document)
      end

      # CA6. Identifying opens a journey of its own, and the requests of the one
      # before are not its. The conversation survives an identity that has not
      # changed — chapter 4.4 §4.3.2 forbids reuse only « if the user
      # authenticates with a different identity ».
      it 'follows neither request once the user identifies anew, keeping the conversation' do
        clicking_at_once(premiere, seconde)

        identify_demo_user
        get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

        zones = response.parsed_body.css('main .demo-request__body')

        expect(zones.pluck('data-outcome')).to eq(%w[idle idle])
        expect(zones.map(&:text).join).to include('Demander le document')

        stub_evidence_request_for(premiere, 'aaaaaaaa-0000-4000-8000-000000000005')
        stub_exchange_state('aaaaaaaa-0000-4000-8000-000000000005', statut: 'pending')
        post demande_path(premiere)

        expect(conversations_asked.uniq.size).to eq(1)
      end

      # CA7. Nothing new is shown: the page names the document and the provider,
      # never the identifier of a requirement. What travels in an address or a
      # `data-` attribute is outside the constraint, so only the text is read.
      it 'makes no requirement identifier readable, before the clicks as after them' do
        expect(rendered_identifiers).to be_empty

        clicking_at_once(premiere, seconde)

        expect(rendered_identifiers).to be_empty
      end

      def rendered_identifiers
        get admin_demo_documents_path(version: 'v2.0', procedure: 'T1')

        response.parsed_body.at_css('main').text.scan(%r{\h{8}-\h{4}-\h{4}-\h{4}-\h{12}|https://sr\.\S+})
      end

      # The browser holds one cookie and both clicks leave with it: the second
      # is sent before the first answer has reached it. Restoring it by hand is
      # what makes a sequence of `POST` play a race rather than a sequence.
      def clicking_at_once(*requirements)
        held = cookies[session_cookie]

        requirements.each do |requirement|
          cookies[session_cookie] = held
          post demande_path(requirement)
        end
      end

      def session_cookie = Rails.application.config.session_options.fetch(:key)
    end

    def document = "%PDF-1.4\npremier".b

    def autre_document = "%PDF-1.4\nsecond".b
  end

  # A journey opened from the sign-in page of the other line, which leaves
  # every request of it in that line.
  describe 'POST /admin/demo/v1.2/T1/demande' do
    before do
      identify_demo_user(version: 'v1.2')
      stub_directory_signature
      stub_directory_body('dsd', 'dataservices-by-evidencetype', provider_announcing('oots-edm:v1.2'))
      stub_oots_france_public_keys
      stub_evidence_request
      stub_exchange_state
      get admin_demo_documents_path(version: 'v1.2', procedure: 'T1')
    end

    it 'asks in 1.2, and files it' do
      post demande_path(version: 'v1.2')

      expect(evidence_request_query).to include('specification' => 'oots-edm:v1.2', 'codePays' => 'FR')
      expect(Demo::Request.last.specification).to eq(EdmSpecification::V1_2)
    end

    # RG11 of OOTS-237: a journey plays one line, and the pages of the other
    # are not its own.
    it 'sends a click made under the other line back to the screen the line is chosen on' do
      post demande_path

      expect(response).to redirect_to(admin_demo_root_path)
      expect(contract_demands).to be_empty
    end
  end

  # The Finnish capture, its access point announcing another line: made in the
  # spec, as `spec/fixtures/README.md` has a body no capture holds made.
  def provider_announcing(line) = common_services_answer('dsd_data_services_fi').first.sub('oots-edm:v2.0', line)

  def demande_path(uuid = exigence, version: 'v2.0')
    admin_demo_demande_path(exigence: uuid, type: named_type(uuid), version:, procedure: 'T1')
  end

  # The document of the one evidence type each card of these cases names.
  def justificatif_path(uuid)
    admin_demo_justificatif_path(exigence: uuid, type: EvidenceType.new(id: Demo::Request.first.evidence_type_id).uuid,
      version: 'v2.0', procedure: 'T1')
  end
end
