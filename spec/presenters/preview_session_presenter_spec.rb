require 'rails_helper'

RSpec.describe PreviewSessionPresenter do
  # CA8: the size of the document follows the language of the page.
  it 'writes the size of the document in the language of the page' do
    presenter = described_class.new(build(:preview_session, document: Base64.strict_encode64('x' * 1_536)))

    expect(presenter.document_size).to eq('1,5 ko')
    expect(I18n.with_locale(:en) { presenter.document_size }).to eq('1.5 KB')
  end

  # CA4 of OOTS-307: a link nobody opened within T2 reads as run out, even once
  # the second request came, before the sweep as after it, which no longer
  # holds the first request nor the document.
  it 'says the time is up on a link never opened past T2, the second request held' do
    session = create(:preview_session, issued_at: 17.minutes.ago, second_request: '<second/>',
      second_request_sent_at: 16.minutes.ago)

    expect(described_class.new(session)).to have_attributes(state: :expired, identification_required?: false)
    session.expire!
    expect(described_class.new(session.reload).state).to eq(:expired)
    expect(session).to have_attributes(first_request: nil, document: nil)
  end

  # Nothing of the request before the identity check, and a refusal instead
  # of it once failed.
  describe 'the identity check' do
    let(:session) { build(:preview_session) }

    it 'asks an unidentified browser to identify before the decision page' do
      expect(described_class.new(session)).to be_identification_required
      expect(described_class.new(session, verdict: :confirmed)).not_to be_identification_required
    end

    it 'asks nobody to identify to read that the link has run out' do
      session.issued_at = 17.minutes.ago

      expect(described_class.new(session)).not_to be_identification_required
    end

    it 'refuses a refused browser, and offers it no way back of an address it did not conclude' do
      presenter = described_class.new(session, verdict: :refused)

      expect(presenter.state).to eq(:refused)
      expect(presenter).not_to be_offers_return
    end

    it 'refuses any browser on an address the check concluded, offering the way back to the refused one alone' do
      session.assign_attributes(status: 'failed', identification: PreviewSession::MISMATCHED)

      expect(described_class.new(session)).to have_attributes(state: :refused, identification_required?: false,
        offers_return?: false)
      expect(described_class.new(session, verdict: :refused)).to have_attributes(offers_return?: true,
        follows_return?: false)
      expect(described_class.new(session, verdict: :confirmed)).to have_attributes(state: :refused,
        offers_return?: false)
      expect(described_class.new(session, verdict: :rejected)).to have_attributes(offers_return?: false)
    end

    # OOTS-287: no document matches the user, who reads so only once
    # recognised, and is never sent back on their own.
    it 'tells a recognised browser that no document matches, and asks any other to identify first' do
      session.assign_attributes(unmatched: true, document: nil, status: 'decided',
        return_location: 'https://portail.example/retour')

      expect(described_class.new(session)).to have_attributes(state: :unmatched, identification_required?: true)
      expect(described_class.new(session, verdict: :confirmed)).to have_attributes(state: :unmatched,
        identification_required?: false, offers_return?: true, leaves_by_redirection?: false)
    end

    it 'keeps an unmatched address open until the recognised browser reads it' do
      session.assign_attributes(unmatched: true, document: nil)

      expect(described_class.new(session)).to have_attributes(state: :open, identification_required?: true)
    end

    # The answer gone, nothing is left to check against: no second
    # identification, and the way back stays the deciding browser's.
    it 'asks nobody to identify once answered, and offers an unknown browser no way back' do
      session.assign_attributes(status: 'answered', return_location: 'https://portail.example/retour')
      presenter = described_class.new(session)

      expect(presenter).to have_attributes(state: :recorded, identification_required?: false, offers_return?: false,
        leaves_by_redirection?: false)
    end
  end

  # OOTS-377 RG1 and RG2: whole minutes, rounded down, at the instant of
  # rendering.
  describe 'the time left to choose' do
    let(:now) { Time.zone.parse('2026-12-04 10:00:00') }
    let(:clock) { instance_double(Clock, now:) }

    def minutes_left(session) = described_class.new(session, clock:).minutes_left

    # CA1
    it 'counts T2 from the issue while the second request is missing' do
      expect(minutes_left(build(:preview_session, :visited, issued_at: now - 6.minutes))).to eq(10)
    end

    # CA2
    it 'counts T3 from the stamp of the second request once it has come' do
      session = build(:preview_session, :visited, issued_at: now - 10.minutes, second_request_sent_at: now - 2.minutes)

      expect(minutes_left(session)).to eq(38)
    end

    it 'says no minute is left under one' do
      session = build(:preview_session, :visited, issued_at: now - 10.minutes,
        second_request_sent_at: now - 40.minutes + 30.seconds)

      expect(minutes_left(session)).to eq(0)
    end
  end

  # OOTS-377 RG10 and RG11, CA9 and CA10.
  describe 'the title of the evidence' do
    def presenter(titles)
      first_request = Struct.new(:evidence_type).new(EvidenceType.new(id: 'type', descriptions: titles))
      described_class.new(build(:preview_session), first_request:)
    end

    it 'names the evidence in the language of the page, which needs no language of its own' do
      both = presenter('FR' => 'Justificatif de test', 'EN' => 'Test evidence')

      expect(both).to have_attributes(evidence_title: 'Justificatif de test', evidence_title_language: nil)
      I18n.with_locale(:en) do
        expect(both).to have_attributes(evidence_title: 'Test evidence', evidence_title_language: nil)
      end
    end

    it 'declares the language of a title in another one' do
      expect(presenter('DE' => 'Testnachweis')).to have_attributes(evidence_title: 'Testnachweis',
        evidence_title_language: 'de')
      expect(presenter('EN' => 'Test evidence')).to have_attributes(evidence_title_language: 'en')
      expect(presenter('' => 'Nachweis')).to have_attributes(evidence_title_language: nil)
    end
  end

  # OOTS-377 RG3: the choice is said while the session holds it.
  it 'recalls the choice recorded until the answer has gone' do
    session = create(:preview_session, :visited)
    session.decide!(accepted: false)

    expect(described_class.new(session).recorded_decision).to eq('refused')
    session.conclude!
    expect(described_class.new(session.reload).recorded_decision).to be_nil
  end
end
