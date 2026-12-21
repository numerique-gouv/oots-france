require 'rails_helper'

RSpec.describe 'Admin::Journal::Subjects' do
  before { sign_in_as_administrator }

  let(:person) { { family_name: 'Königreich', given_name: 'Ada', date_of_birth: '1990-01-01' } }

  it 'finds every exchange concerning a person' do
    matching = create(:audit_event, :about_a_person, exchange_id: 'la-sienne')
    other = create(:audit_event, exchange_id: 'une-other')

    post admin_journal_subjects_path, params: person

    expect(response.body).to include(matching.exchange_id)
    expect(response.body).not_to include(other.exchange_id)
  end

  # The key folds the case: two member states spell a name differently and
  # mean one person.
  it 'ignores the case the name was typed in' do
    create(:audit_event, :about_a_person, exchange_id: 'la-sienne')

    post admin_journal_subjects_path, params: person.merge(family_name: 'KÖNIGREICH')

    expect(response.body).to include('la-sienne')
  end

  # Two fields build no key: searching anyway would hand back the whole journal
  # under a heading claiming the opposite.
  it 'searches nothing until all three fields are given' do
    create(:audit_event, :about_a_person, exchange_id: 'la-sienne')

    post admin_journal_subjects_path, params: { family_name: 'Königreich', given_name: 'Ada' }

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include('la-sienne')
  end

  it 'names on screen a criterion it could not read' do
    post admin_journal_subjects_path, params: { family_name: %w[a b], given_name: 'Ada', date_of_birth: '1990-01-01' }

    expect(response.body).to include(CGI.escapeHTML(I18n.t('admin.journal.subjects.show.refused')))
    expect(response.body).to include(CGI.escapeHTML(
      I18n.t('activemodel.errors.models.subject_search.unreadable'),
    ))
  end

  # A format the key cannot compose finds nobody: say so, rather than answer
  # "no exchange" as though the question had been asked.
  it 'refuses a date of birth that is not ISO 8601' do
    post admin_journal_subjects_path, params: { family_name: 'Königreich', given_name: 'Ada', date_of_birth: '01/01/1990' }

    expect(response.body).to include(CGI.escapeHTML(
      I18n.t('activemodel.errors.models.subject_search.attributes.date_of_birth.format'),
    ))
    # And above all not the empty-search message: saying « aucun échange ne
    # concerne cette personne » of a search that never ran asserts about the
    # person what is only known about the query.
    expect(response.body).not_to include(I18n.t('admin.journal.subjects.show.empty.person'))
  end

  SubjectSearch.permitted.each do |criterion|
    it "writes under its field that the criterion #{criterion} could not be read" do
      post admin_journal_subjects_path, params: { criterion => %w[a b] }

      expect_field_in_error(response.parsed_body, criterion.to_s)
    end
  end

  it 'writes the refusal of the date of birth under its field, the alert above the forms' do
    post admin_journal_subjects_path, params: { family_name: 'Königreich', given_name: 'Ada', date_of_birth: '01/01/1990' }

    expect_field_in_error(response.parsed_body, 'date_of_birth')
    expect_alert_above_form(response.parsed_body, admin_journal_subjects_path)
  end

  it 'refuses a date of birth the calendar has not' do
    post admin_journal_subjects_path, params: { family_name: 'Königreich', given_name: 'Ada', date_of_birth: '1990-13-32' }

    expect(response.body).to include(CGI.escapeHTML(
      I18n.t('activemodel.errors.models.subject_search.attributes.date_of_birth.format'),
    ))
    expect(response.body).not_to include(I18n.t('admin.journal.subjects.show.empty.person'))
  end

  # Equality and nothing else: no prefix, no fragment.
  it 'matches nothing on a name that is merely close' do
    create(:audit_event, :about_a_person, exchange_id: 'la-sienne')

    post admin_journal_subjects_path, params: person.merge(family_name: 'Königreic')

    expect(response.body).not_to include('la-sienne')
  end

  it 'says so when nobody matches' do
    post admin_journal_subjects_path, params: { family_name: 'Personne', given_name: 'Nulle', date_of_birth: '1900-01-01' }

    expect(response.body).to include(I18n.t('admin.journal.subjects.show.empty.person'))
  end

  # The empty state sits where the legend would: an identity named on the one
  # and called « ce sujet » on the other would contradict itself on one screen.
  it 'names the organisation when nothing concerns it either' do
    post admin_journal_subjects_path, params: { legal_person_identifier: 'FR/DE/INCONNU' }

    expect(response.body).to include(I18n.t('admin.journal.subjects.show.empty.organisation'))
  end

  # Chapter 4.5.1 allows the organisation as much as the natural person, and
  # article 17 asks the same question of it.
  it 'finds every exchange concerning an organisation' do
    matching = create(:audit_event, :about_an_organisation, exchange_id: 'la-sienne')
    other = create(:audit_event, exchange_id: 'une-autre')

    post admin_journal_subjects_path, params: { legal_person_identifier: 'FR/DE/A2635542Y' }

    expect(response.body).to include(matching.exchange_id)
    expect(response.body).not_to include(other.exchange_id)
  end

  # The legend above the results says which identity was asked about, where the
  # title and the callout above say « personne » for both forms.
  it 'names in the results the identity the form searched' do
    create(:audit_event, :about_an_organisation)

    post admin_journal_subjects_path, params: { legal_person_identifier: 'FR/DE/A2635542Y' }

    expect(response.body).to include(I18n.t('admin.journal.subjects.show.caption.organisation'))
    expect(response.body).not_to include(I18n.t('admin.journal.subjects.show.caption.person'))
  end

  it 'names the natural person in the results of her own form' do
    create(:audit_event, :about_a_person)

    post admin_journal_subjects_path, params: person

    expect(response.body).to include(I18n.t('admin.journal.subjects.show.caption.person'))
  end

  it 'ignores the case the identifier was typed in' do
    create(:audit_event, :about_an_organisation, exchange_id: 'la-sienne')

    post admin_journal_subjects_path, params: { legal_person_identifier: 'fr/de/a2635542y' }

    expect(response.body).to include('la-sienne')
  end

  # Two forms on one page post to one action, so a forged request can name
  # both. Answering one of them would answer a question nobody asked.
  it 'refuses a request naming both identities at once' do
    create(:audit_event, :about_an_organisation, exchange_id: 'la-sienne')

    post admin_journal_subjects_path, params: { **person, legal_person_identifier: 'FR/DE/A2635542Y' }

    expect(response.body).to include(CGI.escapeHTML(
      I18n.t('activemodel.errors.models.subject_search.both_identities'),
    ))
    expect(response.body).not_to include('la-sienne')
    expect(response.body).not_to include(I18n.t('admin.journal.subjects.show.empty.person'))
    expect(response.body).not_to include(I18n.t('admin.journal.subjects.show.empty.organisation'))
  end

  # One stray field is enough to refuse: the rejection is on `any?`, not on a
  # whole person, so that no request can slip a name past the organisation it
  # names alongside.
  it 'refuses a request leaving one field of a person beside an identifier' do
    create(:audit_event, :about_an_organisation, exchange_id: 'la-sienne')

    post admin_journal_subjects_path, params: { family_name: 'Königreich', legal_person_identifier: 'FR/DE/A2635542Y' }

    expect(response.body).to include(CGI.escapeHTML(
      I18n.t('activemodel.errors.models.subject_search.both_identities'),
    ))
    expect(response.body).not_to include('la-sienne')
  end

  # The journal wrote this line without a key, so a search would find nothing:
  # saying that nothing concerns the subject would be false.
  describe 'a subject whose key the journal does not index' do
    let(:long_person) { person.merge(family_name: unindexable_name) }
    let(:refusal) { I18n.t('activemodel.errors.models.subject_search.unindexable') }

    it 'refuses to search a person of such a name, and says why' do
      create(:audit_event, exchange_id: 'la-sienne', **AuditEvent.subject(build(:natural_person, **long_person)))

      post admin_journal_subjects_path, params: long_person

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(CGI.escapeHTML(I18n.t('admin.journal.subjects.show.refused')))
      expect(response.body).to include(CGI.escapeHTML(refusal))
      expect(response.body).not_to include(I18n.t('admin.journal.subjects.show.empty.person'))
      expect(response.body).not_to include('la-sienne')
      expect(response.parsed_body.css('table')).to be_empty
    end

    it 'refuses to search an organisation of such an identifier' do
      post admin_journal_subjects_path, params: { legal_person_identifier: unindexable_name }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(CGI.escapeHTML(refusal))
      expect(response.body).not_to include(I18n.t('admin.journal.subjects.show.empty.organisation'))
      expect(response.parsed_body.css('table')).to be_empty
    end

    it 'records no reading of the journal' do
      expect { post admin_journal_subjects_path, params: long_person }.not_to change(JournalReading, :count)
    end

    it 'says it in English to whoever chose English' do
      cookies[:locale] = 'en'

      post admin_journal_subjects_path, params: long_person

      expect(response.body).to include(
        CGI.escapeHTML(I18n.t('activemodel.errors.models.subject_search.unindexable', locale: :en)),
      )
    end
  end

  # The fourth page to render the shared events table, and the one a spec of the
  # listing would not cover: its own controller has to eager-load the exchange
  # for the mark to be asked at all.
  it 'marks a row naming an exchange whose identifier no message carried' do
    exchange = create(:exchange, :legacy_line, :delivered)
    create(:audit_event, :about_a_person, event_type: 'request_received',
      exchange_id: exchange.exchange_id)

    post admin_journal_subjects_path, params: { family_name: 'Königreich', given_name: 'Ada',
                                                date_of_birth: '1990-01-01' }

    expect(response.body).to include(I18n.t('components.minted_identifier.label'))
  end

  # Both forms are on the page whatever was searched: the identity is chosen by
  # the button, not by a selector that would have to be set first.
  it 'offers the two forms of the page at once' do
    get admin_journal_subjects_path

    expect(response.body).to include(CGI.escapeHTML(I18n.t('admin.journal.subjects.show.person_legend')))
    expect(response.body).to include(CGI.escapeHTML(I18n.t('admin.journal.subjects.show.organisation_legend')))
  end

  it 'keeps the three fields filled with what was submitted' do
    create(:audit_event, :about_a_person, exchange_id: 'la-sienne')

    post admin_journal_subjects_path, params: person

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('la-sienne')
    person.each do |field, value|
      expect(response.parsed_body.at_css("input[name=#{field}]")['value']).to eq(value)
    end
  end

  it 'answers a refused search with 422' do
    post admin_journal_subjects_path, params: { family_name: 'Königreich', given_name: 'Ada', date_of_birth: '01/01/1990' }

    expect(response).to have_http_status(:unprocessable_content)
  end

  # An address carrying the criteria is the leak this page closes: it searches
  # nothing, so that nobody keeps such a link for its results.
  it 'searches nothing from criteria in an address' do
    create(:audit_event, :about_a_person, exchange_id: 'la-sienne')

    expect { get admin_journal_subjects_path(person) }.not_to change(JournalReading, :count)

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include('la-sienne')
    expect(response.parsed_body.at_css('input[name=family_name]')['value']).to be_blank
  end

  it 'posts both forms, so that no criterion lands in the address' do
    get admin_journal_subjects_path

    expect(response.parsed_body.css("form[action='#{admin_journal_subjects_path}']").pluck('method'))
      .to eq(%w[post post])
  end

  # The request log reads the parameters through this filter, and the path it
  # writes is the filtered one.
  [
    { family_name: 'Königreich', given_name: 'Ada', date_of_birth: '1990-01-01' },
    { legal_person_identifier: 'FR/DE/A2635542Y' },
  ].each do |criteria|
    it "filters #{criteria.keys.to_sentence} out of what the request log writes" do
      post admin_journal_subjects_path, params: criteria

      expect(request.filtered_parameters.slice(*criteria.keys.map(&:to_s)))
        .to eq(criteria.keys.to_h { |key| [key.to_s, '[FILTERED]'] })
      expect(request.filtered_path).to eq(admin_journal_subjects_path)
    end
  end

  describe 'the trace of reading' do
    it 'records who searched a person and how many events came back, and nothing of the person' do
      create(:audit_event, :about_a_person)

      expect { post admin_journal_subjects_path, params: person }.not_to change(AuditEvent, :count)

      reading = JournalReading.sole
      expect(reading).to have_attributes(kind: 'subject_search', subject_kind: 'person', results_count: 1,
        administrator_email: ProConnectStubs::AGENT_EMAIL, audit_event_id: nil, conversation_id: nil)
      stored = reading.attributes_before_type_cast.values.join(' ')
      [*person.values, AuditEvent.subject_key(**person)].each { |value| expect(stored).not_to include(value) }
    end

    it 'lists nothing when its reading cannot be traced' do
      create(:audit_event, :about_a_person, exchange_id: 'la-sienne')
      allow(JournalReading).to receive(:create!).and_raise(ActiveRecord::RecordInvalid)

      post admin_journal_subjects_path, params: person

      expect(response).not_to have_http_status(:ok)
      expect(response.parsed_body.css('.fr-table')).to be_empty
    end

    it 'records a search of an organisation' do
      post admin_journal_subjects_path, params: { legal_person_identifier: 'FR/DE/A2635542Y' }

      expect(JournalReading.sole).to have_attributes(subject_kind: 'organisation', results_count: 0)
    end

    # It never queried the journal, so it read nobody's data.
    it 'records nothing of an incomplete search' do
      expect { post admin_journal_subjects_path, params: { family_name: 'Königreich', given_name: 'Ada' } }
        .not_to change(JournalReading, :count)
    end

    it 'records nothing of a refused search' do
      expect { post admin_journal_subjects_path, params: { **person, date_of_birth: '01/01/1990' } }
        .not_to change(JournalReading, :count)
    end
  end
end
