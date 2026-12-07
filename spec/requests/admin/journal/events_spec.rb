require 'rails_helper'

RSpec.describe 'Admin::Journal::Events' do
  before { sign_in_as_administrator }

  describe 'GET /admin/journal' do
    # An equality and not a presence: the DSFR marks as current whatever crumb
    # carries no address, so two of them would read as two places at once.
    it 'says where the reader stands' do
      get admin_journal_root_path

      expect(response.parsed_body.css(".fr-breadcrumb__link[aria-current='true']").text)
        .to eq(I18n.t('admin.journal.events.index.title'))
    end

    it 'announces that the article of its lede opens in a new window' do
      get admin_journal_root_path

      expect(response.parsed_body.at_css('a[href*="eur-lex"]')['title']).to eq("l'article 17 - nouvelle fenêtre")
    end

    it 'leads to the search by person' do
      get admin_journal_root_path

      expect(response.parsed_body.css("a[href='#{admin_journal_subjects_path}']")).not_to be_empty
    end

    it 'lists the events, most recent first' do
      older = create(:audit_event, occurred_at: 2.days.ago, exchange_id: 'ancienne')
      newer = create(:audit_event, occurred_at: 1.hour.ago, exchange_id: 'recente')

      get admin_journal_root_path

      expect(response).to have_http_status(:ok)
      expect(response.body.index(newer.exchange_id)).to be < response.body.index(older.exchange_id)
    end

    # A refusal never opens an exchange, and a crash between journalling an
    # arrival and opening its own leaves the same shape. A listing built by
    # joining would make either disappear, which is why this page starts from
    # the events.
    it 'shows an exchange that has no local exchange' do
      create(:audit_event, event_type: 'request_received', exchange_id: 'sans-exchange-locale')

      get admin_journal_root_path

      expect(response.body).to include('sans-exchange-locale')
      expect(Exchange.count).to eq(0)
    end

    # What the row carries, without saying which side each stood on: the
    # procedure leads to its page, the country is the correspondent's, and it is
    # for the reader to conclude — the event type says enough.
    it 'leads to the procedure and names the country of the correspondent' do
      create(:audit_event, event_type: 'request_sent', procedure_code: 'S1', country_code: 'FI')

      get admin_journal_root_path

      expect(response.body).to include(admin_common_services_procedure_path('S1'))
      expect(response.body).to include(CountryTagComponent.flag('FI'))
    end

    it 'invents neither where the event recorded neither' do
      create(:audit_event, event_type: 'response_received', procedure_code: nil, country_code: nil,
        exchange_id: 'sans-rien')

      get admin_journal_root_path

      # The listing abbreviates the identifiers, so the row is found by the whole
      # one the link carries in its title rather than by its text.
      ligne = response.parsed_body.css('tbody tr').find { |row| row.to_html.include?('sans-rien') }

      expect(ligne.text).not_to include(CountryTagComponent.flag(Settings.common_services_country_code))
    end

    # The `title` carries the whole identifier whether the label is abbreviated
    # or not, so an assertion on the body proves nothing about which was
    # rendered: the link's own text is the only thing that tells them apart.
    it 'abbreviates the identifiers it lists, keeping the whole one reachable' do
      event = create(:audit_event, exchange_id: 'e0a6a5b7-6b2e-4b9c-9a63-8f0c6d3a1b01')

      get admin_journal_root_path

      montre = response.parsed_body.css("[title='#{event.exchange_id}']").first
      expect(montre.text.strip).to eq('…3a1b01')
    end

    # The conversation page is built from the exchanges naming it and answers 404
    # when none does — so a response naming a conversation France never opened
    # must read as text, exactly as its exchange already does.
    it 'offers no link to a conversation no exchange names' do
      event = create(:audit_event, event_type: 'response_received',
        exchange_id: '88888888-8888-8888-8888-888888888899',
        conversation_id: '5fe50e16-d6b8-4005-b5ec-0ab097f39999')

      get admin_journal_root_path

      expect(response.parsed_body.css("[title='#{event.conversation_id}']")).not_to be_empty
      expect(response.parsed_body.css("a[title='#{event.conversation_id}']")).to be_empty
    end

    # The markers are shaped like the neighbouring one, and deliberately not
    # like French words: the page also renders every type's label in its filter,
    # so a marker that reads as one would match a label and never a listing.
    it 'narrows on an event type' do
      create(:audit_event, event_type: 'request_sent', exchange_id: 'exclu-par-le-filtre')
      create(:audit_event, event_type: 'error_received', exchange_id: 'attendu-du-filtre')

      get admin_journal_root_path(event_type: 'error_received')

      expect(response.body).to include('attendu-du-filtre')
      expect(response.body).not_to include('exclu-par-le-filtre')
    end

    # OOTS-390, CA7: the two answers that did not go through, told apart.
    it 'narrows on the answers whose outcome is unknown' do
      create(:audit_event, event_type: 'answer_not_sent', exchange_id: 'exclu-par-le-filtre')
      create(:audit_event, event_type: 'answer_outcome_unknown', exchange_id: 'attendu-du-filtre')

      get admin_journal_root_path(event_type: 'answer_outcome_unknown')

      expect(response.body).to include('attendu-du-filtre')
      expect(response.body).not_to include('exclu-par-le-filtre')
    end

    # The filter refuses it rather than ignoring it: widening a listing under a
    # heading claiming the opposite is what `SubmittedCriteria` exists to stop.
    it 'refuses an unknown event type rather than widening the listing' do
      create(:audit_event, exchange_id: 'visible-sans-filtre')

      get admin_journal_root_path(event_type: 'charabia')

      expect(response.body).not_to include('visible-sans-filtre')
      expect(response.body).to include(CGI.escapeHTML(I18n.t('admin.unreadable')))
    end
  end

  # Rendered, not merely raised: `full_messages` is what looks the translation
  # up, and a missing key takes the whole page down with it.
  # These types record that nothing else happened, so each has a badge and a
  # label of its own — both derived from `EVENT_TYPES`, which is exactly why a
  # type added without them would go unnoticed until an operator met it.
  it 'shows the lines that record that nothing else happened' do
    create(:audit_event, event_type: 'message_unreadable', message_id: 'un-message',
      exchange_id: nil, conversation_id: nil, procedure_code: nil, evidence_requester_id: nil)
    create(:audit_event, event_type: 'message_unhandled', ebms_action: 'SomethingElse')
    create(:audit_event, event_type: 'answer_not_sent', message_id: nil)
    create(:audit_event, event_type: 'answer_outcome_unknown', message_id: nil)

    get admin_journal_root_path

    %w[message_unreadable message_unhandled answer_not_sent answer_outcome_unknown].each do |type|
      expect(response.body).to include(CGI.escapeHTML(I18n.t("admin.journal.event_types.#{type}")))
    end
  end

  it 'names on screen a criterion it could not read' do
    get admin_journal_root_path(procedure_code: %w[a b])

    expect(response.body).to include(CGI.escapeHTML(I18n.t('admin.unreadable')))
    expect(response.body).to include(CGI.escapeHTML(
      I18n.t('activemodel.attributes.audit_event_filter.procedure_code'),
    ))
  end

  it 'writes the error of a field under it, and sums it up above the form' do
    get admin_journal_root_path(country_code: 'F1')

    body = response.parsed_body
    messages = expect_field_in_error(body, 'country_code')
    alert = body.at_css('.fr-alert--error')
    expect(alert.text).to include(messages.at_css('.fr-message--error').text.strip)
    expect_alert_above_form(response.parsed_body, admin_journal_root_path)
  end

  (AuditEventFilter.permitted - [:page]).each do |criterion|
    it "writes under its field that the criterion #{criterion} could not be read" do
      get admin_journal_root_path(criterion => %w[a b])

      expect_field_in_error(response.parsed_body, criterion.to_s)
    end
  end

  it 'writes under the end of a period read the wrong way round that it is so' do
    get admin_journal_root_path(depuis: '2026-08-10', jusqu_a: '2026-08-01')

    expect_field_in_error(response.parsed_body, 'jusqu_a')
  end

  it 'names on screen a period read the wrong way round' do
    get admin_journal_root_path(depuis: '2026-08-10', jusqu_a: '2026-08-01')

    expect(response.body).to include(CGI.escapeHTML(
      I18n.t('activemodel.errors.models.audit_event_filter.attributes.jusqu_a.before_start'),
    ))
  end

  # A refusal turned away before any exchange was opened names none, so it
  # carries no link — but the journal still holds it.
  it 'shows a refusal that never opened an exchange' do
    create(:audit_event, event_type: 'request_refused', exchange_id: nil, detail: 'jeton invalide')

    get admin_journal_root_path

    expect(response.body).to include(I18n.t('admin.journal.event_types.request_refused'))
  end

  describe 'GET /admin/journal/events/:id' do
    it 'shows every column the event carries, decrypted subject included' do
      event = create(:audit_event, :about_a_person, message_id: 'message-de-la-passerelle')

      get admin_journal_event_path(event)

      expect(response.body).to include('message-de-la-passerelle', 'Königreich')
    end

    # The emptiest line the journal can hold: an envelope the parser refused
    # names no exchange, no conversation, no country and no procedure, so every
    # cell but two is blank. The page has to render it all the same — it is the
    # one an auditor reaches from a gateway message identifier and nothing else.
    it 'shows a line whose every correlation field is empty' do
      event = create(:audit_event, event_type: 'message_unreadable', message_id: 'un-message',
        exchange_id: nil, conversation_id: nil, procedure_code: nil, evidence_requester_id: nil,
        detail: 'Enveloppe illisible')

      get admin_journal_event_path(event)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('un-message', 'Enveloppe illisible')
    end

    # The counterpart of the listing's abbreviation: a page with room shows the
    # identifier whole, and adding `abbreviated:` here would go unnoticed
    # without this.
    it 'shows the identifier whole, where the listing abbreviates it' do
      event = create(:audit_event, exchange_id: 'e0a6a5b7-6b2e-4b9c-9a63-8f0c6d3a1b01')

      get admin_journal_event_path(event)

      montre = response.parsed_body.css("[title='#{event.exchange_id}']").first
      expect(montre.text.strip).to eq(event.exchange_id)
    end

    # Glossed, as the exchange's own page glosses it: a bare `EDM:ERR:0004` says
    # nothing to whoever meets it during an incident.
    it 'says in French what an EDM code means, and points at the chapter' do
      event = create(:audit_event, event_type: 'error_received', edm_error_code: 'EDM:ERR:0004')

      get admin_journal_event_path(event)

      expect(response.body).to include(I18n.t('components.edm_error_code.codes.EDM:ERR:0004'))
      expect(response.parsed_body.css("a[href='#{EdmErrorCodeComponent::CHAPTER_URL}']")).not_to be_empty
    end

    # A correspondent outside the eight codes gets no link: that chapter defines
    # the eight, and pointing at it would make it say what it does not.
    it 'leaves a code the chapter does not define without a link' do
      event = create(:audit_event, event_type: 'error_received', edm_error_code: 'EDM:ERR:9999')

      get admin_journal_event_path(event)

      expect(response.body).to include('EDM:ERR:9999')
      expect(response.parsed_body.css("a[href='#{EdmErrorCodeComponent::CHAPTER_URL}']")).to be_empty
    end

    # The console shows personal data on this page alone, and nothing in a table
    # of twenty columns would say which two the reader is looking at.
    it 'marks the columns it had to decrypt, and only those' do
      event = create(:audit_event, :about_a_person, message_id: 'message-de-la-passerelle')

      get admin_journal_event_path(event)

      expect(marked_rows(response).map { |row| row.at_css('th').text }).to contain_exactly(
        I18n.t('admin.journal.attributes.evidence_subject'),
        I18n.t('admin.journal.attributes.evidence_subject_key'),
      )
    end

    # The column holds one line of JSON with nothing to break at, so the cell cut
    # it off at its edge and the VAT number was shown nowhere at all — data the
    # journal keeps and no screen said, which is what the console exists against.
    it 'shows every field of an organisation subject, its identifiers included' do
      event = create(:audit_event, :about_an_organisation)

      get admin_journal_event_path(event)

      subject = response.parsed_body.at_css('.evidence-subject')

      expect(subject.text).to include('FR12345678901')
      expect(subject.text).to include(I18n.t('components.evidence_subject.fields.identifiers'))
    end

    # The JSON encoder of ActiveSupport writes `&`, `<` and `>` as JSON escapes
    # and leaves the non-ASCII alone: the column carries `\u0026` where the
    # request said `&`, and only a parse undoes it. Showing the raw column showed
    # the escape.
    it 'reads a company name as it arrived, ampersand and accent alike' do
      event = create(:audit_event, :about_an_organisation)

      expect(event.evidence_subject).to include('\u0026')

      get admin_journal_event_path(event)

      expect(response.parsed_body.at_css('.evidence-subject').text).to include('Établissements Dupont & Fils')
    end

    it 'reads a natural person subject field by field, each under its wording' do
      event = create(:audit_event, :about_a_person)

      get admin_journal_event_path(event)

      pairs = response.parsed_body.css('.evidence-subject > dt, .evidence-subject > dd')

      expect(pairs.map { |node| node.text.strip }).to eq([
        I18n.t('components.evidence_subject.fields.family_name'), 'Königreich',
        I18n.t('components.evidence_subject.fields.given_name'), 'Ada',
        I18n.t('components.evidence_subject.fields.date_of_birth'), '1990-01-01',
      ])
    end

    # The Semantic Repository names an evidence type by a URL; an operator who
    # wants to know what a classification covers should not have to copy it.
    it 'opens the evidence type classification the Semantic Repository names' do
      classification = 'https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/869a6748'
      event = create(:audit_event, evidence_type_id: classification)

      get admin_journal_event_path(event)

      expect(response.parsed_body.at_css("a[href='#{classification}']")).to be_present
    end

    # It is read off a received message, so it is whatever the correspondent
    # wrote — and `link_to` escapes the HTML without looking at the scheme.
    it 'leaves as text an evidence type identifier a browser cannot open' do
      event = create(:audit_event, evidence_type_id: 'javascript:alert(1)')

      get admin_journal_event_path(event)

      expect(response.body).to include('javascript:alert(1)')
      expect(response.parsed_body.css('a[href^="javascript:"]')).to be_empty
    end

    # The journal keeps the preview address as it arrived, unvetted — a log
    # archives, it does not vet — so the page is the last place the scheme is
    # looked at before a browser follows it.
    it 'opens the preview space a correspondent asked the user to be sent to' do
      espace = 'https://previsualisation.example.si/espace?jeton=abc'
      event = create(:audit_event, event_type: 'error_received', preview_location: espace)

      get admin_journal_event_path(event)

      expect(response.parsed_body.at_css("a[href='#{espace}']")).to be_present
    end

    # The one the column exists to keep: a foreign correspondent chose it, and
    # `javascript:` would run on our own origin.
    #
    # What this guards is the vetting, not the routing to it: the `else` branch
    # renders escaped text with no anchor at all, so dropping the column from the
    # `case` would leave this green. Its twin above is what pins the routing.
    it 'leaves as text a preview address a browser cannot open' do
      event = create(:audit_event, event_type: 'error_received',
        preview_location: 'javascript:alert(document.domain)')

      get admin_journal_event_path(event)

      expect(response.body).to include('javascript:alert(document.domain)')
      expect(response.parsed_body.css('a[href^="javascript:"]')).to be_empty
    end

    # Chapter 4.8 has the log keep the message whole; the page is where an
    # auditor reads it back, folded so that it does not push the rest away.
    it 'shows the RegRep document, folded behind a control the keyboard reaches' do
      event = create(:audit_event, :with_regrep_body)

      get admin_journal_event_path(event)

      page = response.parsed_body
      button = page.at_css("button[aria-controls='#{CirculatedDocumentComponent.region_id(:regrep_body)}']")

      expect(button).to be_present
      expect(page.at_css("##{CirculatedDocumentComponent.region_id(:regrep_body)} pre").text).to include('QueryRequest')
    end

    # Both documents share the page, each under its own control.
    it 'shows the ebMS header beside the RegRep document, each folded on its own' do
      event = create(:audit_event, :with_regrep_body, :with_ebms_header)

      get admin_journal_event_path(event)

      page = response.parsed_body
      header = CirculatedDocumentComponent.region_id(:ebms_header)

      expect(page.at_css("button[aria-controls='#{header}']")).to be_present
      expect(page.at_css("##{header} pre").text).to include('<eb:MessageId>message-passerelle</eb:MessageId>')
      expect(page.at_css("##{CirculatedDocumentComponent.region_id(:regrep_body)} pre").text).to include('QueryRequest')
    end

    # The document is bytes a correspondent chose, and the page renders them
    # verbatim: escaped by ERB, never `raw`, or the journal would be a way of
    # running someone else's markup in the console.
    it 'escapes what the correspondent sent' do
      event = create(:audit_event, :with_regrep_body, regrep_body: '<script>alert(1)</script>')

      get admin_journal_event_path(event)

      expect(response.parsed_body.css('script').map(&:text)).not_to include('alert(1)')
      expect(response.body).to include('&lt;script&gt;')
    end

    # No chapter fixes an encoding, so the journal keeps a body that is not valid
    # UTF-8 rather than refuse it. The page is then the one place that cannot show
    # what is not text — and it must degrade, not fall over: a crash here would
    # hold every other column of that event hostage to one.
    it 'renders an event whose body is not valid UTF-8' do
      body = +"<query:QueryRequest>\xE9</query:QueryRequest>"
      event = create(:audit_event, :with_regrep_body, regrep_body: body.force_encoding(Encoding::UTF_8))

      get admin_journal_event_path(event)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.at_css("##{CirculatedDocumentComponent.region_id(:regrep_body)} pre").text).to include('QueryRequest')
    end

    # The page indents what it shows and nothing else: the column still answers
    # with the bytes that travelled.
    it 'leaves the body it indents untouched in the journal' do
      body = '<query:QueryRequest xmlns:query="urn:q"><query:Slot>BE</query:Slot></query:QueryRequest>'
      event = create(:audit_event, :with_regrep_body, regrep_body: body)

      get admin_journal_event_path(event)

      expect(response.parsed_body.at_css("##{CirculatedDocumentComponent.region_id(:regrep_body)} pre").text).to include("\n  <query:Slot>")
      expect(event.reload.regrep_body.b).to eq(body.b)
    end

    {
      'is not well-formed' => '<query:QueryRequest><rim:Slot></query:QueryRequest>',
      'declares another encoding' => '<?xml version="1.0" encoding="ISO-8859-1"?><a><b>BE</b></a>'
    }.each do |what, body|
      it "renders an event whose body #{what}, as it is kept" do
        event = create(:audit_event, :with_regrep_body, regrep_body: body)

        get admin_journal_event_path(event)

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.at_css("##{CirculatedDocumentComponent.region_id(:regrep_body)} pre").text).to eq(body)
      end
    end

    it 'marks the document it had to decrypt as it marks the subject' do
      event = create(:audit_event, :with_regrep_body)

      get admin_journal_event_path(event)

      expect(marked_rows(response).map { |row| row.at_css('th').text })
        .to include(I18n.t('admin.journal.attributes.regrep_body'))
    end

    # Most lines of the journal name nobody — a request sent, a refusal — and a
    # padlock on one of those would say the opposite of what it means.
    it 'marks nothing on an event that names no person' do
      create(:audit_event, event_type: 'request_sent').tap do |event|
        get admin_journal_event_path(event)
      end

      expect(marked_rows(response)).to be_empty
    end

    # The two columns coincide with what the model encrypts, so nothing would
    # tell a list written out here from one read off the record. Moving the
    # record's answer proves which of the two the page obeys — and proves at the
    # same time that the mark wraps the column's own reading instead of
    # replacing it, the link surviving under the padlock.
    it 'marks what the record declares encrypted, keeping the column its reading' do
      allow(AuditEvent).to receive(:encrypted_attributes).and_return(Set[:procedure_code])
      event = create(:audit_event, procedure_code: 'S1')

      get admin_journal_event_path(event)

      expect(marked_rows(response).map { |row| row.at_css('th').text })
        .to contain_exactly(I18n.t('admin.journal.attributes.procedure_code'))
      expect(marked_rows(response).first.at_css('.decrypted-value a'))
        .to have_attributes(text: 'S1')
    end

    def same_subject_form(response)
      response.parsed_body.css("form[action='#{admin_journal_subjects_path}']").sole
    end

    def hidden_criteria(form)
      form.css('input[type=hidden]').to_h { |input| [input['name'], input['value']] }.except('authenticity_token')
    end

    # The button that runs the search: `SubjectSearch.criteria_for` composes its
    # criteria, from the subject and not from the key, whose case is lost. A
    # form posting them, never a link, which would write them in the address.
    it 'leads to what else concerns the same person, with the case unspoilt' do
      event = create(:audit_event, :about_a_person)

      get admin_journal_event_path(event)

      form = same_subject_form(response)
      expect(form['method']).to eq('post')
      expect(hidden_criteria(form))
        .to eq('family_name' => 'Königreich', 'given_name' => 'Ada', 'date_of_birth' => '1990-01-01')
      expect(response.parsed_body.css('a[href*="journal/subjects?"]')).to be_empty
    end

    # The organisation's own form of the search, with the identifier alone —
    # the triplet is a birth it has none of.
    it 'leads to what else concerns the same organisation' do
      event = create(:audit_event, :about_an_organisation)

      get admin_journal_event_path(event)

      expect(hidden_criteria(same_subject_form(response))).to eq('legal_person_identifier' => 'FR/DE/A2635542Y')
    end

    it 'records who read the event' do
      event = create(:audit_event)

      expect { get admin_journal_event_path(event) }.not_to change(AuditEvent, :count)

      expect(JournalReading.sole).to have_attributes(kind: 'event', audit_event_id: event.id,
        administrator_email: ProConnectStubs::AGENT_EMAIL, conversation_id: nil, subject_kind: nil)
    end

    it 'shows nothing of the event when its reading cannot be traced' do
      event = create(:audit_event, :about_a_person)
      allow(JournalReading).to receive(:create!).and_raise(ActiveRecord::RecordInvalid)

      get admin_journal_event_path(event)

      expect(response).not_to have_http_status(:ok)
      expect(response.parsed_body.css('.decrypted-value')).to be_empty
    end

    it 'records nothing of an event that does not exist' do
      get admin_journal_event_path(0)

      expect(response).to have_http_status(:not_found)
      expect(JournalReading.count).to eq(0)
    end

    # A subject a correspondent answered short of a field composes neither form
    # of key. The page reads it all the same, and offers no search a query would
    # answer with nothing.
    it 'offers no search by subject where no key could be composed' do
      event = create(:audit_event, :about_an_incomplete_person)

      get admin_journal_event_path(event)

      expect(response.parsed_body.css("form[action='#{admin_journal_subjects_path}']")).to be_empty
    end

    # It carries the only written reason for the refusal, and its exchange does
    # not exist: nothing else leads to it.
    it 'opens the page of a refusal that never opened an exchange' do
      event = create(:audit_event, event_type: 'request_refused', exchange_id: nil,
        detail: 'Le bénéficiaire doit être renseigné')

      get admin_journal_event_path(event)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Le bénéficiaire doit être renseigné')
    end

    # The journal does not record a version — `audit_events` has no such column
    # — so the page reads it off the exchange the event names, and says so
    # beside the row that names it.
    describe 'the version of the exchange the event names' do
      it 'gives the version its exchange was conducted in' do
        exchange = create(:exchange, :legacy_line)
        event = create(:audit_event, event_type: 'request_received', exchange_id: exchange.exchange_id)

        get admin_journal_event_path(event)

        expect(response.body).to include(I18n.t('admin.journal.exchanges.attributes.specification'))
        expect(response.body).to include(EdmSpecification::V1_2.identifier)
        expect(response.body).to include(I18n.t('components.minted_identifier.label'))
      end

      it 'gives none where the event names no exchange at all' do
        event = create(:audit_event, event_type: 'request_refused', exchange_id: nil,
          detail: 'Le bénéficiaire doit être renseigné')

        get admin_journal_event_path(event)

        expect(response.body).not_to include(I18n.t('admin.journal.exchanges.attributes.specification'))
        expect(response.body).not_to include(I18n.t('components.minted_identifier.label'))
      end

      # A response can name an exchange France never opened: the identifier
      # stays written, with neither link nor mark.
      it 'gives none where the exchange it names was never opened' do
        event = create(:audit_event, exchange_id: 'e0a6a5b7-6b2e-4b9c-9a63-8f0c6d3a1b99')

        get admin_journal_event_path(event)

        expect(response.body).to include(event.exchange_id)
        expect(response.body).not_to include(admin_journal_exchange_path(event.exchange_id))
        expect(response.body).not_to include(I18n.t('admin.journal.exchanges.attributes.specification'))
        expect(response.body).not_to include(I18n.t('components.minted_identifier.label'))
      end

      # The refusal of a version choice: the exchange exists and the row leads
      # to it, but it was conducted in no version and wears no mark.
      it 'gives none where its exchange settled on no version' do
        exchange = create(:exchange, :unsettled_line, :failed)
        event = create(:audit_event, event_type: 'request_refused', exchange_id: exchange.exchange_id)

        get admin_journal_event_path(event)

        expect(response.body).to include(admin_journal_exchange_path(exchange.exchange_id))
        expect(response.body).not_to include(I18n.t('admin.journal.exchanges.attributes.specification'))
        expect(response.body).not_to include(I18n.t('components.minted_identifier.label'))
      end
    end

    it 'answers 404 for an event the journal never wrote' do
      get admin_journal_event_path(id: 0)

      expect(response).to have_http_status(:not_found)
    end
  end

  # The listing renders the same table as the exchange page and the conversation
  # page: marking it here marks all four.
  describe 'the marked rows of the listing' do
    it 'marks the rows naming an exchange whose identifier no message carried' do
      minted = create(:exchange, :legacy_line)
      named = create(:exchange)
      create(:audit_event, event_type: 'request_received', exchange_id: minted.exchange_id)
      create(:audit_event, event_type: 'request_sent', exchange_id: named.exchange_id)

      get admin_journal_root_path

      marked = response.parsed_body.css('tbody tr')
        .select { |row| row.text.include?(I18n.t('components.minted_identifier.label')) }

      expect(marked.size).to eq(1)
      expect(marked.first.text).to include(minted.exchange_id.last(6))
    end
  end

  # CA9 of OOTS-254, on the lines the receiving path really writes: a request of
  # the 1.2 line, answered, leads from each of its lines to the exchange France
  # minted for it and to its conversation.
  describe 'the lines of a request received on the 1.2 line' do
    include ActiveSupport::Testing::TimeHelpers

    let(:message) { earlier_line_envelope }

    before do
      travel_to(Time.zone.parse('2026-08-11T09:22:22.000Z'))
      IncomingMessage::Process.call(message_id: 'un-message',
        gateway: gateway_accepting_submissions(retrieve: message), audit_trail: AuditTrail.new)
    end

    it 'links each one to its exchange, marked, and to its conversation' do
      exchange = Exchange.sole

      get admin_journal_root_path

      rows = response.parsed_body.css('tbody tr')
      expect(rows.size).to eq(2)
      rows.each do |row|
        expect(row.at_css("a[href='#{admin_journal_exchange_path(exchange.exchange_id)}']")).to be_present
        expect(row.at_css("a[href='#{admin_journal_conversation_path(message.conversation_id)}']")).to be_present
        expect(row.text).to include(I18n.t('components.minted_identifier.label'))
      end
    end
  end

  def marked_rows(response)
    response.parsed_body.css('tbody tr').select { |row| row.at_css('.decrypted-value') }
  end
end
