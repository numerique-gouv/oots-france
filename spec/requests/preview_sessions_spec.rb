require 'rails_helper'

RSpec.describe 'The preview space' do
  include ActiveSupport::Testing::TimeHelpers
  include ActiveJob::TestHelper

  # Read in French, as chosen at the selector: without a choice, the space
  # speaks the language of the browser, English by default.
  before { cookies[:locale] = 'fr' }

  # Another browser, whose user reads French too.
  def open_another_browser
    reset!
    cookies[:locale] = 'fr'
  end

  let!(:session) { create(:preview_session) }
  let(:page) { response.parsed_body }

  # The segment of the line the session was issued for, which every address of
  # the space carries.
  def segment = session.specification.segment

  def visit_space(token = session.token, params: {}) = get(preview_session_path(segment, token), params:)

  def space_path(params = {}) = preview_session_path(segment, session.token, params)

  def identify(params = {}, **) = identify_in_preview_space(space_path(params), **)

  describe 'a first visit within T2' do
    before do
      identify
      visit_space
    end

    # CA7: no operator session, who asks and for what, the document offered.
    it 'shows who asks for which document, and offers it' do
      expect(response).to have_http_status(:ok)
      expect(page.text).to include('Requêteur de test')
      link = page.at_css("a[href='#{preview_session_document_path(segment, session.token)}']")

      expect(link).to have_attributes(attributes: include('target', 'rel', 'title'))
      expect([link['target'], link['rel'], link['download']]).to eq(['_blank', 'noopener', nil])
      expect(link['title']).to end_with('nouvelle fenêtre')
    end

    it 'shows the pre-production badge of the site in its header' do
      expect(page.at_css('.fr-header__service-title .fr-badge').text).to eq('Préproduction')
      expect(page.at_css('.fr-header__service-tagline').text.squish)
        .to eq('Échange de justificatifs entre administrations européennes')
    end

    # CA7 and CA8: two radio buttons and nothing to type.
    it 'asks for a decision and nothing else' do
      expect(page.css('input[type=radio]').pluck('value')).to eq(PreviewSession::DECISIONS)
      expect(page.css('input:not([type=radio]):not([type=hidden]):not([type=submit]), textarea, select')).to be_empty
    end

    # OOTS-377 CA1 and CA4: the time left, and a button that is never disabled.
    it 'says the time left to choose, and leaves the button active' do
      travel_to(session.issued_at + 6.minutes) { visit_space }

      expect(page.at_css('p.fr-text--sm').text.squish)
        .to eq("Vous avez environ 10 minutes pour choisir, à compter de l'affichage de cette page.")
      expect(page.at_css('input[type=submit]')['disabled']).to be_nil
    end

    # OOTS-377: the use of the document is chosen unless the user says
    # otherwise, and nothing takes the focus on a first display.
    it 'offers the use of the document checked' do
      expect(page.css('input[type=radio][checked]').pluck('value')).to eq([PreviewSession::ACCEPTED])
      expect(page.css('[autofocus]')).to be_empty
    end

    # OOTS-377 CA2: T3 from the stamp of the second request, and under a
    # minute, no count.
    it 'counts T3 once the second request has come, and says when under a minute is left' do
      session.hold!(raw: '<second/>', sent_at: Time.current, message_id: 'second', answering: nil, return_location: nil)
      time_left = -> { response.parsed_body.at_css('p.fr-text--sm').text.squish }

      travel(2.minutes) { visit_space }
      expect(time_left.call).to eq("Vous avez environ 38 minutes pour choisir, à compter de l'affichage de cette page.")
      travel(40.minutes - 90.seconds) { visit_space }
      expect(time_left.call).to eq("Vous avez environ 1 minute pour choisir, à compter de l'affichage de cette page.")
      travel(40.minutes - 30.seconds) { visit_space }
      expect(time_left.call).to eq("Vous avez moins d'une minute pour choisir.")
    end

    # OOTS-377 CA12
    it 'titles the tab after the page, then the site' do
      expect(page.at_css('title').text).to eq('Votre document avant son envoi - OOTS-France')
    end

    # CA26: chapter 4.8 §3.2, the URL visited — the visit before the
    # identification as much as the one after.
    it 'journals the visit with the address visited' do
      expect(AuditEvent.where(event_type: 'preview_visited').pluck(:exchange_id, :preview_location))
        .to eq([[session.exchange_id, "http://www.example.com#{space_path}"]] * 2)
    end
  end

  # OOTS-377 CA10: a title in another language than the page's says which.
  describe 'a type titled in German alone' do
    let!(:session) { create(:preview_session, first_request: titled_in_german) }

    def titled_in_german
      document = Nokogiri::XML(Rails.root.join('spec/fixtures/incoming/reel/requete.xml').read)
      rewrite_body(document) do |body|
        body.sub(%r{<sdg:Title lang="EN">[^<]*</sdg:Title>}, '')
          .sub(%r{<sdg:Title lang="FR">[^<]*</sdg:Title>}, '<sdg:Title lang="DE">Testnachweis</sdg:Title>')
      end
      document.to_xml
    end

    it 'declares the language of the title' do
      identify
      visit_space

      title = page.css('.fr-text--lead strong').last
      expect([title.text, title['lang']]).to eq(%w[Testnachweis de])
    end
  end

  # CA8: the document offered is the one the answer will carry.
  it 'serves the very document it keeps' do
    identify
    get preview_session_document_path(segment, session.token)

    expect(response.media_type).to eq('application/pdf')
    expect(response.headers['Content-Disposition']).to start_with('inline')
    expect(response.body).to eq(session.document_bytes)
  end

  # CA9: once the choice is made, the document is no longer served.
  it 'no longer serves the document once the choice is made' do
    identify
    session.decide!(accepted: true)
    get preview_session_document_path(segment, session.token)

    expect(response).to have_http_status(:not_found)
  end

  # CA10: an address France did not issue says nothing of any request.
  it 'says an unknown link is no longer valid' do
    visit_space('inconnu')

    expect(response).to have_http_status(:not_found)
    expect(page.at_css('h1').text).to eq(I18n.t('preview_sessions.show.invalid.title'))
    expect(page.text).not_to include('Requêteur de test')
  end

  # CA12 of OOTS-237: the same UUID under the segment of the other line is an
  # address France did not issue, and says nothing of the request either.
  describe 'the segment of the line' do
    let!(:session) { create(:preview_session, :legacy_line) }

    it 'says the link is no longer valid under the segment of the other line' do
      get preview_session_path('v2.0', session.token)

      expect(response).to have_http_status(:not_found)
      expect(page.at_css('h1').text).to eq(I18n.t('preview_sessions.show.invalid.title'))
      expect(page.text).not_to include('Requêteur de test')
    end

    it 'serves the space under the segment it was issued with, and nothing else under the other' do
      identify
      get preview_session_path('v1.2', session.token)
      expect(response).to have_http_status(:ok)
      expect(session.location).to end_with("/previsualisation/v1.2/#{session.token}")

      get preview_session_document_path('v2.0', session.token)
      expect(response).to have_http_status(:not_found)
    end
  end

  it 'says the delay ran out past T2' do
    travel(17.minutes) { visit_space }

    expect(page.at_css('h1').text).to eq(I18n.t('preview_sessions.show.expired.title'))
  end

  describe 'the choice' do
    before { identify }

    def choose(choice) = post(preview_session_choice_path(segment, session.token), params: { choice: })

    # CA12, and article 17(2): the decision is logged, the interaction ends.
    it 'records the decision and stops offering one' do
      choose('accepted')
      follow_redirect!

      expect(session.reload.decision).to eq('accepted')
      expect(AuditEvent.find_by(event_type: 'preview_decided').detail).to eq('accepted')
      expect(response.parsed_body.css('input[type=radio]')).to be_empty
    end

    # OOTS-377: a second sending of the form — a double click, a reload —
    # records nothing more and answers nothing more.
    it 'records the first choice alone' do
      session.hold!(raw: '<second/>', sent_at: Time.current,
        message_id: 'second', answering: nil, return_location: nil)

      expect {
        choose('accepted')
        choose('refused')
      }.to have_enqueued_job(AnswerPreviewedRequestJob).exactly(:once)
      expect(session.reload.decision).to eq('accepted')
      expect(AuditEvent.where(event_type: 'preview_decided').count).to eq(1)
    end

    it 'records nothing once the link has run out' do
      travel(17.minutes) { choose('accepted') }

      expect(session.reload.decision).to be_nil
      expect(AuditEvent.where(event_type: 'preview_decided')).to be_empty
    end

    # OOTS-377 CA5 to CA7: the error is in the tab's title, the focus in the
    # group whose name carries it, and nothing announces what loaded with the
    # page.
    it 'refuses an empty choice, and says so' do
      choose('')

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at_css('.fr-message--error').text).to eq("Choisissez d'utiliser ce document ou non.")
      expect(page.at_css('title').text).to eq('Erreur : Votre document avant son envoi - OOTS-France')
      fieldset = page.at_css('fieldset#choix')
      expect(fieldset.to_h).to include('role' => 'group', 'aria-labelledby' => 'choix-legende choix-erreur')
      expect(fieldset.css('[autofocus]').pluck('id')).to eq(['choix-accepted'])
      expect(fieldset.css('[checked]')).to be_empty
      expect(page.css('[aria-live]')).to be_empty
    end

    # OOTS-377 CA3: the choice recalled while the session holds it.
    it 'recalls the choice made, until the answer has gone' do
      choose('accepted')
      follow_redirect!
      expect(response.parsed_body.text).to include("Vous avez choisi d'utiliser ce document dans votre démarche.")

      session.reload.conclude!
      visit_space
      expect(page.text).not_to include('Vous avez choisi')
    end

    it 'recalls a refusal' do
      choose('refused')
      follow_redirect!

      expect(response.parsed_body.text).to include('Vous avez choisi de ne pas utiliser ce document.')
    end

    # CA16: the second request waiting, the answer goes by job.
    it 'answers a second request already waiting' do
      session.hold!(raw: '<second/>', sent_at: Time.current,
        message_id: 'second', answering: nil, return_location: 'https://portail.example/retour')

      expect { choose('refused') }.to have_enqueued_job(AnswerPreviewedRequestJob).with(session.id)
    end

    # CA16 on 2.0: the way back once the second request has come, not before.
    it 'waits for the second request before offering the way back, then takes it' do
      choose('accepted')
      visit_space

      expect(page.text).to include(I18n.t('preview_sessions.return.awaiting'))
      session.update!(return_location: 'https://portail.example/retour')
      get preview_session_return_path(segment, session.token)

      zone = response.parsed_body.at_css('[data-controller=preview-return]')
      expect(zone.at_css('a')['href']).to eq('https://portail.example/retour')
      expect(zone['data-preview-return-follow-value']).to eq('true')
    end

    # The choice made and the way back known, the space has nothing more to
    # say: it sends the user back, from the choice as from a later visit.
    it 'sends the user straight back to the procedure once the way is known' do
      session.hold!(raw: '<second/>', sent_at: Time.current,
        message_id: 'second', answering: nil, return_location: 'https://portail.example/retour')

      choose('accepted')
      expect(response).to redirect_to('https://portail.example/retour')
      expect(response).to have_http_status(:see_other)

      visit_space
      expect(response).to redirect_to('https://portail.example/retour')
    end
  end

  # OOTS-287 RG3 and RG5: no document matches the user, who reads so once
  # recognised, and is offered nothing to choose.
  describe 'an address no document matches' do
    let!(:session) { create(:preview_session, :unmatched) }

    def heading = page.at_css('h1').text

    it 'says to the recognised user that no document matches them, naming who asks and for what' do
      identify
      visit_space

      expect(response).to have_http_status(:ok)
      expect(heading).to eq('Aucun document ne vous correspond')
      expect(page.text).to include('Requêteur de test')
      expect(page.css('input[type=radio], a[href$="/document"]')).to be_empty
      expect(page.text).to include(I18n.t('preview_sessions.return.awaiting'))
      expect(session.reload.status).to eq('decided')
    end

    # CA2 of OOTS-306: how the preview ended, logged once, the page read again.
    it 'logs that no document matched, once' do
      identify
      2.times { visit_space }

      expect(AuditEvent.where(event_type: 'preview_decided').pluck(:detail)).to eq([PreviewSession::UNMATCHED])
    end

    it 'speaks the language the header chose' do
      identify
      get preview_session_path(segment, session.token, locale: 'en')
      follow_redirect! if response.redirect?

      expect(heading).to eq('No document matches you')
      expect(page.text).not_to include('Confirm my choice')
    end

    it 'offers the way back as a button, without taking it' do
      session.hold!(raw: '<second/>', sent_at: Time.current, message_id: 'second', answering: nil,
        return_location: 'https://portail.example/retour')
      identify

      expect { visit_space }.to have_enqueued_job(AnswerPreviewedRequestJob).with(session.id)
      expect(response).to have_http_status(:ok)
      zone = page.at_css('[data-controller=preview-return]')
      expect(zone.at_css('a.fr-btn')['href']).to eq('https://portail.example/retour')
      expect(zone['data-preview-return-follow-value']).to eq('false')
    end

    it 'keeps saying so once answered, without naming who asked' do
      identify
      visit_space
      session.reload.update!(return_location: 'https://portail.example/retour')
      session.conclude!
      expect { visit_space }.not_to have_enqueued_job(AnswerPreviewedRequestJob)

      expect(heading).to eq('Aucun document ne vous correspond')
      expect(page.text).to include(I18n.t('preview_sessions.show.unmatched.concluded'))
      expect(page.text).not_to include('Requêteur de test')
      expect(page.at_css('a.fr-btn')['href']).to eq('https://portail.example/retour')
    end

    it 'serves no document, and takes no decision' do
      identify
      get preview_session_document_path(segment, session.token)
      expect(response).to have_http_status(:not_found)

      post preview_session_choice_path(segment, session.token), params: { choice: 'accepted' }
      expect(session.reload.decision).to be_nil
      expect(AuditEvent.where(event_type: 'preview_decided')).to be_empty
    end

    describe 'on the 1.2 line' do
      let!(:session) { create(:preview_session, :unmatched, :legacy_line) }

      it 'offers the way back the visit brought' do
        identify({ returnurl: 'https://portail.example/retour' })
        visit_space

        expect(page.at_css('a.fr-btn')['href']).to eq('https://portail.example/retour')
      end
    end
  end

  describe 'the 1.2 line' do
    let!(:session) { create(:preview_session, :legacy_line) }

    before { identify }

    # CA17: the way back comes with the visit, offered as soon as the choice is made.
    it 'sends the user back by the way the visit brought, as soon as the choice is made' do
      visit_space(params: { returnurl: 'https://portail.example/retour', returnmethod: 'GET' })
      post preview_session_choice_path(segment, session.token), params: { choice: 'accepted' }

      expect(response).to redirect_to('https://portail.example/retour')
    end

    # Chapter 4.9 v1.2.3 §5: another method than GET is followed by a form
    # with an empty body.
    it 'offers the way back as a form when the visit asked for POST' do
      visit_space(params: { returnurl: 'https://portail.example/retour', returnmethod: 'post' })
      post preview_session_choice_path(segment, session.token), params: { choice: 'refused' }
      follow_redirect!

      form = response.parsed_body.at_css("form[action='https://portail.example/retour']")
      expect(form['method']).to eq('post')
      expect(form['data-preview-return-target']).to eq('way')
      expect(form.css('input')).to be_empty
      expect(AuditEvent.find_by(event_type: 'preview_decided').detail).to eq('refused')
    end

    # Once the choice is made, a later visit no longer moves the way back the
    # page offers.
    it 'keeps the way back once the choice is made' do
      visit_space(params: { returnurl: 'https://portail.example/retour' })
      post preview_session_choice_path(segment, session.token), params: { choice: 'accepted' }
      visit_space(params: { returnurl: 'https://ailleurs.example/' })

      expect(session.reload.return_location).to eq('https://portail.example/retour')
    end

    it 'falls back on GET for a method chapter 4.9 does not name' do
      visit_space(params: { returnurl: 'https://portail.example/retour', returnmethod: 'DELETE' })

      expect(session.reload.return_method).to eq('GET')
    end

    # CA18: no safe way back, a warning, and the decision all the same.
    it 'warns a user who came without a safe way back' do
      allow(Settings).to receive(:oots_france_url).and_return('https://oots.example')
      visit_space(params: { returnurl: 'http://portail.example/retour' })

      expect(page.at_css('.fr-alert--warning .fr-alert__title').text).to eq('Attention')
      expect(page.css('input[type=radio]').size).to eq(2)
    end
  end

  # The user identifies again before anything of the request is shown
  # (chapter 4.9 §2, steps 15-20).
  describe 'the identity check' do
    def page_title = response.parsed_body.at_css('h1').text

    # CA1: to the declared FranceConnect+, European flow, substantial level,
    # back to the space's own address — and nothing of the request first.
    it 'sends an unidentified visitor to FranceConnect+ before naming anything' do
      stub_france_connect
      visit_space

      departure = URI.parse(response.headers['Location'])
      query = URI.decode_www_form(departure.query).to_h
      expect("#{departure.scheme}://#{departure.host}#{departure.path}")
        .to eq(FranceConnectStubs::AUTHORIZATION_ENDPOINT)
      expect(query).to include('acr_values' => 'eidas2', 'idp_hint' => 'eidas-bridge',
        'redirect_uri' => "#{FranceConnectStubs::PROCEDURE_URL}/previsualisation_franceconnect/retour_connexion")
      expect(response.body).not_to include('Requêteur de test')
    end

    # The real FranceConnect+ wherever the deployment declares it, and no
    # choice offered.
    it 'sends to the real FranceConnect+ once the deployment declares it' do
      stub_france_connect
      stub_real_france_connect
      visit_space

      expect(response.headers['Location']).to start_with(FranceConnectStubs::REAL_AUTHORIZATION_ENDPOINT)
    end

    # CA1: neither the document, nor the choice, nor the way back.
    it 'serves an unidentified visitor nothing of the request' do
      session.update!(first_visited_at: Time.current, return_location: 'https://portail.example/retour')

      get preview_session_document_path(segment, session.token)
      expect(response).to have_http_status(:not_found)
      post preview_session_choice_path(segment, session.token), params: { choice: 'accepted' }
      expect(response).to have_http_status(:not_found)
      get preview_session_return_path(segment, session.token)
      expect(response).to have_http_status(:not_found)
      expect(session.reload.decision).to be_nil
    end

    # CA2 and CA7: the person of the request, the decision page, and no second
    # round trip at the next visit.
    it 'opens the decision page to the person of the request, and remembers them' do
      identify
      expect(response).to redirect_to(space_path)

      visit_space
      expect(page.css('input[type=radio]').size).to eq(2)
      expect(AuditEvent.find_by(event_type: 'preview_identified').detail).to eq('confirmed')
    end

    it 'ignores case, outer blanks and the Unicode form' do
      identify(userinfo: FranceConnectStubs::REQUESTED_USERINFO.merge('family_name' => ' DUPONT ',
        'given_name' => "sophie\u0301".unicode_normalize(:nfd).delete("\u0301")))
      visit_space

      expect(page_title).to eq(I18n.t('preview_sessions.show.open.title'))
    end

    # CA3 and CA9: another person sees no document, the address is concluded,
    # and the journal keeps the outcome and nothing of who came.
    it 'refuses someone else, concludes the address, and journals only the outcome' do
      identify(userinfo: FranceConnectStubs::REQUESTED_USERINFO.merge('birthdate' => '1965-11-26'))
      visit_space

      expect(page_title).to eq(I18n.t('preview_sessions.show.refused.title'))
      expect(page.css('input[type=radio]')).to be_empty
      expect(session.reload).to have_attributes(status: 'failed', identification: 'mismatched')
      event = AuditEvent.find_by(event_type: 'preview_identified')
      expect(event.detail).to eq('mismatched')
      expect(event.attributes.values.join).not_to include('1965-11-26')
      get preview_session_document_path(segment, session.token)
      expect(response).to have_http_status(:not_found)
    end

    # CA5: FranceConnect+ coming back with an error, or a level below eidas2.
    it 'refuses an identification FranceConnect+ declined' do
      stub_france_connect
      visit_space
      state = URI.decode_www_form(URI.parse(response.headers['Location']).query).to_h.fetch('state')
      get preview_franceconnect_retour_connexion_path, params: { error: 'access_denied', state: }

      expect(session.reload).to have_attributes(status: 'failed', identification: 'unauthenticated')
      expect(AuditEvent.find_by(event_type: 'preview_identified').detail).to eq('unauthenticated')
    end

    it 'refuses a level below the substantial one' do
      identify(acr: 'eidas1')

      expect(session.reload.identification).to eq('unauthenticated')
    end

    # CA6: a revisit, from any browser, says so and sends nobody to identify.
    it 'says the evidence cannot be provided at a revisit, without a second identification' do
      identify(userinfo: FranceConnectStubs::REQUESTED_USERINFO.merge('birthdate' => '1965-11-26'))
      open_another_browser
      visit_space

      expect(response).to have_http_status(:ok)
      expect(page_title).to eq(I18n.t('preview_sessions.show.refused.title'))
    end

    # CA3 and CA4 on 2.0: the second request waiting is answered at once.
    it 'answers the second request already waiting' do
      session.hold!(raw: '<second/>', sent_at: Time.current,
        message_id: 'second', answering: nil, return_location: 'https://portail.example/retour')

      expect { identify(userinfo: FranceConnectStubs::REQUESTED_USERINFO.merge('birthdate' => '1965-11-26')) }
        .to have_enqueued_job(AnswerPreviewedRequestJob).with(session.id)
    end

    # On 2.0, the way back once the second request has come, offered and not
    # followed — the user reads the refusal first.
    it 'offers the way back once known, without taking it' do
      identify(userinfo: FranceConnectStubs::REQUESTED_USERINFO.merge('birthdate' => '1965-11-26'))
      visit_space
      expect(page.text).to include(I18n.t('preview_sessions.return.awaiting'))

      session.update!(return_location: 'https://portail.example/retour')
      get preview_session_return_path(segment, session.token)

      zone = response.parsed_body.at_css('[data-controller=preview-return]')
      expect(zone['data-preview-return-follow-value']).to eq('false')
      expect(zone.at_css('a')['href']).to eq('https://portail.example/retour')
    end

    # A check failed by another browser after the user decided does not undo
    # the decision, and shows that browser no way back of theirs.
    it 'leaves a decided address be, and shows another browser no way back' do
      identify
      post preview_session_choice_path(segment, session.token), params: { choice: 'accepted' }
      session.update!(return_location: 'https://portail.example/retour')
      open_another_browser
      identify(userinfo: FranceConnectStubs::REQUESTED_USERINFO.merge('birthdate' => '1965-11-26'))
      visit_space

      expect(session.reload).to have_attributes(status: 'decided', identification: nil)
      expect(page_title).to eq(I18n.t('preview_sessions.show.refused.title'))
      expect(page.text).not_to include('portail.example')
    end

    # A return carrying another `state` — a forged link, another tab's
    # departure — neither consumes the departure nor concludes the address.
    it 'refuses a return whose state is not the departure\'s, and leaves the address open' do
      stub_france_connect
      visit_space
      state = URI.decode_www_form(URI.parse(response.headers['Location']).query).to_h.fetch('state')
      get preview_franceconnect_retour_connexion_path, params: { error: 'access_denied', state: 'forge' }

      expect(response).to have_http_status(:bad_request)
      expect(session.reload).to have_attributes(status: 'pending', identification: nil)
      expect(AuditEvent.where(event_type: 'preview_identified')).to be_empty

      get preview_franceconnect_retour_connexion_path, params: { error: 'access_denied', state: }
      expect(session.reload.identification).to eq('unauthenticated')
    end

    it 'refuses a return replayed after the departure was spent' do
      departure = identify
      get preview_franceconnect_retour_connexion_path, params: { code: 'un-code', state: departure.fetch('state') }

      expect(response).to have_http_status(:bad_request)
      expect(AuditEvent.where(event_type: 'preview_identified').count).to eq(1)
    end

    # FranceConnect+ unreachable at the exchange of the code: nobody failed.
    it 'leaves the address open when FranceConnect+ cannot be reached on the return' do
      stub_france_connect
      visit_space
      state = URI.decode_www_form(URI.parse(response.headers['Location']).query).to_h.fetch('state')
      stub_request(:post, FranceConnectStubs::TOKEN_ENDPOINT).to_timeout
      get preview_franceconnect_retour_connexion_path, params: { code: 'un-code', state: }

      expect(response).to have_http_status(:service_unavailable)
      expect(page_title).to eq(I18n.t('preview_sessions.show.unavailable.title'))
      expect(page.at_css("a[href='#{space_path}']")).to be_present
      expect(session.reload).to have_attributes(status: 'pending', identification: nil)
      expect(AuditEvent.where(event_type: 'preview_identified')).to be_empty
    end

    # An answer FranceConnect+ gave, unmotivated or not, is a refusal.
    it 'concludes the address when FranceConnect+ refuses the code' do
      stub_france_connect
      visit_space
      state = URI.decode_www_form(URI.parse(response.headers['Location']).query).to_h.fetch('state')
      stub_request(:post, FranceConnectStubs::TOKEN_ENDPOINT).to_return(status: 400, body: '<html>refusé</html>')
      get preview_franceconnect_retour_connexion_path, params: { code: 'un-code', state: }

      expect(session.reload.identification).to eq('unauthenticated')
    end

    it 'leaves the address open when FranceConnect+ fails on its side' do
      stub_france_connect
      visit_space
      state = URI.decode_www_form(URI.parse(response.headers['Location']).query).to_h.fetch('state')
      stub_request(:post, FranceConnectStubs::TOKEN_ENDPOINT).to_return(status: 503)
      get preview_franceconnect_retour_connexion_path, params: { code: 'un-code', state: }

      expect(response).to have_http_status(:service_unavailable)
      expect(session.reload.identification).to be_nil
    end

    # A correspondent's way back is carried through the identification only
    # where the cookie of the departure can hold it with the rest.
    it 'departs without a way back too long for its cookie' do
      stub_france_connect
      visit_space(params: { returnurl: "https://portail.example/#{'a' * 4000}" })

      expect(response.headers['Location']).to start_with(FranceConnectStubs::AUTHORIZATION_ENDPOINT)
    end

    # Measured as the cookie serialises it: `<` alone weighs six bytes there.
    it 'departs without a way back that escapes beyond its cookie' do
      stub_france_connect
      visit_space(params: { returnurl: "https://portail.example/#{'<' * 1000}" })

      expect(response.headers['Location']).to start_with(FranceConnectStubs::AUTHORIZATION_ENDPOINT)
    end

    it 'departs with the longest way back it keeps, and a method of any length' do
      stub_france_connect
      visit_space(params: { returnurl: "https://portail.example/#{'a' * 1000}", returnmethod: 'x' * 4000 })

      expect(response.headers['Location']).to start_with(FranceConnectStubs::AUTHORIZATION_ENDPOINT)
    end

    it 'departs without a way back that is not a string' do
      stub_france_connect
      visit_space(params: { returnurl: ['https://portail.example/'] * 300, returnmethod: { a: 'x' * 4000 } })

      expect(response.headers['Location']).to start_with(FranceConnectStubs::AUTHORIZATION_ENDPOINT)
    end

    it 'leaves the address open when TLS towards FranceConnect+ fails' do
      stub_france_connect
      visit_space
      state = departure_query.fetch('state')
      stub_request(:post, FranceConnectStubs::TOKEN_ENDPOINT).to_raise(Faraday::SSLError.new('certificat'))
      get preview_franceconnect_retour_connexion_path, params: { code: 'un-code', state: }

      expect(response).to have_http_status(:service_unavailable)
      expect(session.reload.identification).to be_nil
    end

    # A 5xx is an outage, even motivated in the body.
    it 'leaves the address open when FranceConnect+ fails on its side with a motivation' do
      stub_france_connect
      visit_space
      state = URI.decode_www_form(URI.parse(response.headers['Location']).query).to_h.fetch('state')
      stub_request(:post, FranceConnectStubs::TOKEN_ENDPOINT).to_return(status: 503,
        body: { error: 'temporarily_unavailable' }.to_json, headers: { 'Content-Type' => 'application/json' })
      get preview_franceconnect_retour_connexion_path, params: { code: 'un-code', state: }

      expect(response).to have_http_status(:service_unavailable)
      expect(session.reload.identification).to be_nil
    end

    it 'shows nothing of the request when no FranceConnect+ is declared' do
      allow(Settings).to receive(:preview_france_connect_instance).and_return(nil)
      visit_space

      expect(response).to have_http_status(:service_unavailable)
      expect(response.body).not_to include('Requêteur de test')
      expect(page.css('input[type=radio], a[href$="/document"]')).to be_empty
    end

    # The answer gone, nothing is left to check: no second identification,
    # nothing journalled, and no way back offered to a browser that did not
    # choose.
    it 'sends nobody to identify on an answered address' do
      session.update!(status: 'answered', first_request: nil, return_location: 'https://portail.example/retour')
      visit_space

      expect(response).to have_http_status(:ok)
      expect(page_title).to eq(I18n.t('preview_sessions.show.recorded.title'))
      expect(response.body).not_to include('portail.example')
    end

    # One verdict per address: identifying for one request opens no other.
    it 'opens no other address to a browser identified for one' do
      other = create(:preview_session)
      identify
      get preview_session_path(segment, other.token)

      expect(response.headers['Location']).to start_with(FranceConnectStubs::AUTHORIZATION_ENDPOINT)
      get preview_session_document_path(segment, other.token)
      expect(response).to have_http_status(:not_found)
    end

    # A confirmed browser can no longer decide once someone's failure has
    # concluded the address.
    it 'takes no decision on an address a failed check concluded' do
      identify
      session.fail_identification!(PreviewSession::MISMATCHED)
      post preview_session_choice_path(segment, session.token), params: { choice: 'accepted' }

      expect(session.reload).to have_attributes(status: 'failed', decision: nil)
      expect(AuditEvent.where(event_type: 'preview_decided')).to be_empty
      get preview_session_document_path(segment, session.token)
      expect(response).to have_http_status(:not_found)
      visit_space
      expect(page_title).to eq(I18n.t('preview_sessions.show.refused.title'))
    end

    it 'answers a return no departure explains in plain text' do
      get preview_franceconnect_retour_connexion_path, params: { code: 'un-code', state: 'inconnu' }

      expect(response).to have_http_status(:bad_request)
      expect(response.media_type).to eq('text/plain')
    end

    it 'says identification is impossible when FranceConnect+ does not answer' do
      stub_france_connect
      stub_request(:get, FranceConnectStubs::DISCOVERY_URL).to_return(status: 503)
      visit_space

      expect(response).to have_http_status(:service_unavailable)
      expect(page_title).to eq(I18n.t('preview_sessions.show.unavailable.title'))
    end

    it 'keeps the departure and the verdict in cookies no script reads' do
      stub_france_connect
      visit_space
      expect(written_cookie('preview_identification')).to match(/httponly/i).and match(/samesite=lax/i)

      identify
      expect(written_cookie('preview_verdicts')).to match(/httponly/i).and match(/samesite=lax/i)
    end

    # OOTS-301 CA5: the recognition stays that of the browser which identified.
    it 'sends another browser to identify on an address still open, and serves it nothing' do
      identify
      open_another_browser
      visit_space

      expect(response.headers['Location']).to start_with(FranceConnectStubs::AUTHORIZATION_ENDPOINT)
      get preview_session_document_path(segment, session.token)
      expect(response).to have_http_status(:not_found)
    end

    # The cookie store writes the whole session back with every response that
    # read it: a request that left before the departure, or the return, and is
    # answered after it puts the session from before back into the browser.
    describe 'beside a request of the same browser answered late' do
      let!(:instance) { stub_france_connect(userinfo: FranceConnectStubs::REQUESTED_USERINFO) }

      # The zone of the documents page the demonstration procedure re-asks
      # while it waits.
      def demo_zone_path
        admin_demo_demande_path(version: 'v2.0', procedure: ProcedureCode::ADMITTED.first, exigence: SecureRandom.uuid)
      end

      # Requests `path`, keeps the cookies its response wrote, runs the block,
      # then writes those cookies back over the browser's: a response that
      # left before the block and arrives after it.
      def answered_late(path)
        get path
        late = written_cookies
        uri = URI(request.url)
        yield.tap { cookies.merge(late, uri) }
      end

      def depart
        visit_space(params: departure_params)
        departure_query
      end

      def departure_params = {}

      def return_identified(departure)
        stub_france_connect_tokens(granted_id_token(instance, departure, {}), issuer: instance.issuer)
        get preview_franceconnect_retour_connexion_path, params: { code: 'un-code', state: departure.fetch('state') }
      end

      before { sign_in }

      # OOTS-301 CA1
      it 'recognises the return from FranceConnect+' do
        departure = answered_late(demo_zone_path) { depart }
        return_identified(departure)

        expect(response).to redirect_to(space_path)
        visit_space
        expect(page.css('input[type=radio]').size).to eq(2)
      end

      # OOTS-301 CA2
      it "recognises the return although another address's zone of return answered late" do
        other = create(:preview_session)
        departure = answered_late(preview_session_return_path(segment, other.token)) { depart }
        return_identified(departure)

        expect(response).to redirect_to(space_path)
      end

      # OOTS-301 CA3
      it 'still recognises the identified user when the address is opened again' do
        answered_late(demo_zone_path) { return_identified(depart) }
        visit_space

        expect(response).to have_http_status(:ok)
        expect(page.css('input[type=radio]').size).to eq(2)
      end

      # OOTS-301 CA4
      describe 'on the 1.2 line' do
        let!(:session) { create(:preview_session, :legacy_line) }

        def departure_params = { returnurl: 'https://portail.example/retour', returnmethod: 'POST' }

        it 'keeps the way back of the visit' do
          departure = answered_late(demo_zone_path) { depart }
          return_identified(departure)

          expect(session.reload).to have_attributes(return_location: 'https://portail.example/retour',
            return_method: 'POST')
        end
      end
    end

    # CA8: the way back of the 1.2 visit survives the round trip, and a
    # browser nobody identified cannot move it.
    describe 'on the 1.2 line' do
      let!(:session) { create(:preview_session, :legacy_line) }

      it 'keeps the way back of the visit across the identification' do
        identify({ returnurl: 'https://portail.example/retour', returnmethod: 'POST' })

        expect(session.reload).to have_attributes(return_location: 'https://portail.example/retour',
          return_method: 'POST')
      end

      it 'lets no unidentified browser replace it' do
        identify({ returnurl: 'https://portail.example/retour' })
        open_another_browser
        visit_space(params: { returnurl: 'https://ailleurs.example/' })

        expect(session.reload.return_location).to eq('https://portail.example/retour')
      end

      # A visitor who fails cannot replace the way back a confirmed visit kept,
      # and that way back is shown to neither that visitor nor any other.
      it 'lets no failing visitor replace or read the way back' do
        identify({ returnurl: 'https://portail.example/retour' })
        open_another_browser
        identify({ returnurl: 'https://ailleurs.example/' },
          userinfo: FranceConnectStubs::REQUESTED_USERINFO.merge('birthdate' => '1965-11-26'))

        expect(session.reload.return_location).to eq('https://portail.example/retour')
        visit_space
        expect(page_title).to eq(I18n.t('preview_sessions.show.refused.title'))
        expect(response.body).not_to include('portail.example')
        get preview_session_return_path(segment, session.token)
        expect(response).to have_http_status(:not_found)
        open_another_browser
        visit_space
        expect(page_title).to eq(I18n.t('preview_sessions.show.refused.title'))
        expect(response.body).not_to include('portail.example')
      end

      # On 1.2 the way back of the visit is offered at once after a refusal.
      it 'offers the way back of the visit to a refused user' do
        identify({ returnurl: 'https://portail.example/retour' },
          userinfo: FranceConnectStubs::REQUESTED_USERINFO.merge('birthdate' => '1965-11-26'))
        visit_space

        expect(page.at_css("a[href='https://portail.example/retour']")).to be_present
      end
    end
  end

  # OOTS-308: the demonstration procedure, identified by the fake
  # FranceConnect+, opens the preview of its own request without identifying
  # again where the space would send it to the real one.
  describe 'the demonstration procedure identified by the fake FranceConnect+' do
    def identify_on_the_fake(userinfo: FranceConnectStubs::REQUESTED_USERINFO)
      sign_in
      identify_demo_user(userinfo:)
      stub_real_france_connect
    end

    def journey_id = Demo::Journey.from_session(request.session[:demo_journey]).id

    def requested_in_this_journey(address = session.location, journey: journey_id)
      registered_request(SecureRandom.uuid, journey_id: journey, preview_address: address)
    end

    def sent_to_the_real_france_connect?
      response.redirect? && response.headers['Location'].start_with?(FranceConnectStubs::REAL_AUTHORIZATION_ENDPOINT)
    end

    # CA1.
    it 'shows the document and the choice, and answers the choice' do
      identify_on_the_fake
      requested_in_this_journey
      visit_space

      expect(response).to have_http_status(:ok)
      expect(page.css('input[type=radio]').pluck('value')).to eq(PreviewSession::DECISIONS)
      get preview_session_document_path(segment, session.token)
      expect(response.body).to eq(session.document_bytes)
      post preview_session_choice_path(segment, session.token), params: { choice: 'accepted' }
      expect(session.reload.decision).to eq('accepted')
    end

    it 'dispenses the visitor of the public demonstration, on its own journey, and journals it' do
      identify_demo_user(userinfo: FranceConnectStubs::REQUESTED_USERINFO, entrance: Demo::Entrance::PUBLIC)
      stub_real_france_connect
      public_journey = Demo::Journey.from_session(request.session[Demo::Entrance::PUBLIC.journey_key])
      requested_in_this_journey(journey: public_journey.id)
      visit_space

      expect(response).to have_http_status(:ok)
      expect(page.css('input[type=radio]').pluck('value')).to eq(PreviewSession::DECISIONS)
      expect(AuditEvent.where(event_type: 'preview_identified').pluck(:detail)).to eq([PreviewSession::DISPENSED])
    end

    it 'sends to the real FranceConnect+ the visitor of the public demonstration identified by the real one' do
      stub_france_connect
      identify_demo_user(userinfo: FranceConnectStubs::REQUESTED_USERINFO, instance: real_france_connect,
        entrance: Demo::Entrance::PUBLIC)
      public_journey = Demo::Journey.from_session(request.session[Demo::Entrance::PUBLIC.journey_key])
      requested_in_this_journey(journey: public_journey.id)
      visit_space

      expect(sent_to_the_real_france_connect?).to be(true)
    end

    # CA3.
    it 'journals that the identification was dispensed, and not confirmed' do
      identify_on_the_fake
      requested_in_this_journey
      2.times { visit_space }

      expect(AuditEvent.where(event_type: 'preview_identified').pluck(:detail)).to eq([PreviewSession::DISPENSED])
    end

    # CA2.
    describe 'an address no document matches' do
      let!(:session) { create(:preview_session, :unmatched) }

      it 'says no document matches, without sending the user to identify' do
        identify_on_the_fake
        requested_in_this_journey
        visit_space

        expect(response).to have_http_status(:ok)
        expect(page.at_css('h1').text).to eq('Aucun document ne vous correspond')
      end
    end

    # CA5.
    describe 'on the 1.2 line' do
      let!(:session) { create(:preview_session, :legacy_line) }

      it 'offers the way back the visit brought' do
        identify_on_the_fake
        requested_in_this_journey("#{session.location}?returnurl=https%3A%2F%2Fportail.example%2Fretour&returnmethod=GET")
        visit_space(params: { returnurl: 'https://portail.example/retour', returnmethod: 'GET' })
        post preview_session_choice_path(segment, session.token), params: { choice: 'accepted' }

        expect(response).to redirect_to('https://portail.example/retour')
      end
    end

    # CA4: a request of a foreign requester, or of another journey.
    it 'sends to the real FranceConnect+ for a request this journey did not make' do
      identify_on_the_fake
      visit_space
      expect(sent_to_the_real_france_connect?).to be(true)

      requested_in_this_journey(journey: SecureRandom.uuid)
      visit_space
      expect(sent_to_the_real_france_connect?).to be(true)

      requested_in_this_journey(create(:preview_session).location)
      visit_space
      expect(sent_to_the_real_france_connect?).to be(true)
      expect(AuditEvent.where(event_type: 'preview_identified')).to be_empty
    end

    # CA6.
    it 'sends to the real FranceConnect+ an identity that is not the subject of the request' do
      identify_on_the_fake(userinfo: FranceConnectStubs::REQUESTED_USERINFO.merge('birthdate' => '1965-11-26'))
      requested_in_this_journey
      visit_space

      expect(sent_to_the_real_france_connect?).to be(true)
      expect(AuditEvent.where(event_type: 'preview_identified')).to be_empty
    end

    # CA7.
    it 'sends to the real FranceConnect+ the procedure identified by the real one' do
      sign_in
      stub_france_connect
      identify_demo_user(userinfo: FranceConnectStubs::REQUESTED_USERINFO, instance: real_france_connect)
      requested_in_this_journey
      visit_space

      expect(sent_to_the_real_france_connect?).to be(true)
    end

    # CA8.
    it 'sends to the fake FranceConnect+ a deployment that declares only it' do
      sign_in
      identify_demo_user(userinfo: FranceConnectStubs::REQUESTED_USERINFO)
      requested_in_this_journey
      visit_space

      expect(response.headers['Location']).to start_with(FranceConnectStubs::AUTHORIZATION_ENDPOINT)
    end
  end

  # OOTS-311: « FR - Test with preview, without reauthentication », whose
  # preview chapter 4.9 §1 lets France show without identifying the user again.
  describe 'a type France previews without re-authentication' do
    let!(:session) { create(:preview_session, first_request: asking_for_the_waived_type) }

    def asking_for_the_waived_type
      document = Nokogiri::XML(Rails.root.join('spec/fixtures/incoming/reel/requete.xml').read)
      rewrite_body(document) { |body| asking_for_type(body, Fixtures::REAUTHENTICATION_WAIVED_TYPE) }

      document.to_xml
    end

    def choose(choice) = post(preview_session_choice_path(segment, session.token), params: { choice: })

    def journalled(event_type) = AuditEvent.where(exchange_id: session.exchange_id, event_type:)

    shared_examples 'a preview shown without re-authentication' do
      # CA3.
      it 'shows who asks, the type, the document and the choice to a browser that never identified' do
        visit_space

        expect(response).to have_http_status(:ok)
        expect(page.text).to include('Requêteur de test')
        expect(page.at_css("a[href='#{preview_session_document_path(segment, session.token)}']")).to be_present
        expect(page.css('input[type=radio]').pluck('value')).to eq(PreviewSession::DECISIONS)
        get preview_session_document_path(segment, session.token)
        expect(response.body).to eq(session.document_bytes)
      end

      # CA4 and CA6.
      %w[accepted refused].each do |choice|
        it "records the choice #{choice}, offers none once made, and journals no identity check" do
          visit_space
          choose(choice)
          visit_space

          expect(session.reload.decision).to eq(choice)
          expect(page.css('input[type=radio]')).to be_empty
          expect(journalled('preview_visited').count).to eq(2)
          expect(journalled('preview_decided').pluck(:detail)).to eq([choice])
          expect(journalled('preview_identified')).to be_empty
        end
      end
    end

    describe 'on a deployment that declares only the fake FranceConnect+' do
      before { stub_france_connect }

      it_behaves_like 'a preview shown without re-authentication'
    end

    describe 'on a deployment that declares the real FranceConnect+' do
      before do
        stub_france_connect
        stub_real_france_connect
      end

      it_behaves_like 'a preview shown without re-authentication'
    end

    # CA5.
    describe 'on the 1.2 line' do
      let!(:session) { create(:preview_session, :legacy_line, first_request: asking_for_the_waived_type) }

      it 'offers the way back the visit brought' do
        stub_france_connect
        stub_real_france_connect
        visit_space(params: { returnurl: 'https://portail.example/retour', returnmethod: 'GET' })
        choose('accepted')

        expect(response).to redirect_to('https://portail.example/retour')
        expect(journalled('preview_identified')).to be_empty
      end
    end

    # CA9: the dispensation of OOTS-308 is not asked, and journals nothing.
    {
      'the console' => Demo::Entrance::CONSOLE,
      'the public demonstration' => Demo::Entrance::PUBLIC,
    }.each do |name, entrance|
      it "lets through the browser #{name} identified by the fake FranceConnect+, journalling no check" do
        sign_in if entrance == Demo::Entrance::CONSOLE
        identify_demo_user(userinfo: FranceConnectStubs::REQUESTED_USERINFO, entrance:)
        stub_real_france_connect
        journey = Demo::Journey.from_session(request.session[entrance.journey_key])
        registered_request(SecureRandom.uuid, journey_id: journey.id, preview_address: session.location)
        visit_space

        expect(response).to have_http_status(:ok)
        expect(page.css('input[type=radio]').pluck('value')).to eq(PreviewSession::DECISIONS)
        expect(journalled('preview_identified')).to be_empty
      end
    end
  end
end
