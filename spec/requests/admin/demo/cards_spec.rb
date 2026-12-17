require 'rails_helper'

# The cards the operator adds to the documents page beyond those the Evidence
# Broker lists for the procedure of the journey (RG6 to RG10 of OOTS-253).
RSpec.describe 'Admin::Demo::Cards' do
  # The two requirements `eb_requirements_t1_fr` lists for `T1`, and one the
  # catalogue holds beside them, which Finland serves.
  let(:first_requirement) { 'ffffffff-ffff-ffff-ffff-ffffffffffff' }
  let(:second_requirement) { '2d21a531-d30e-4e30-9e5e-b53d6aedb30b' }
  let(:added_requirement) { '00000000-0000-0000-0000-000000000000' }
  let(:procedure) { 'T1' }

  before do
    sign_in
    identify_demo_user(procedure:)
    stub_code_list
    stub_directory_resolution
    stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_catalogue')
    stub_procedure_requirements('T1', 'eb_requirements_t1_fr')
    stub_procedure_requirements('U1', 'eb_requirements_empty')
    stub_directory('eb', 'evidence-types-by-requirement', 'eb_requirements_empty')
    stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fi', country: 'FI')
    stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_data_services_fi')
  end

  # OOTS-253 CA6, OOTS-439: under the cards of the procedure, a folded section
  # offering every requirement of the catalogue less those the page carries,
  # named as the directory names them, one row and one button each.
  describe 'the choice of a card to add' do
    # OOTS-439 CA1, CA3: folded, under a heading of the page, a search field
    # and no list to choose from.
    it 'folds a search field and its list under a heading of the page' do
      get documents_path

      section = addition.ancestors('section').first
      expect(section.at_css('h2 button').text.squish).to eq('Ajouter un autre justificatif')
      expect(section.at_css('h2 button')['aria-expanded']).to eq('false')
      expect(addition['class']).not_to include('fr-collapse--expanded')
      field = addition.at_css('input[type=search]')
      expect(field['placeholder']).to eq('Rechercher une exigence')
      expect(addition.at_css("label[for='#{field['id']}']")).to have_attributes(text: 'Rechercher une exigence')
      expect(addition.at_css("label[for='#{field['id']}']")['class']).to include('fr-sr-only')
      expect(response.parsed_body.css('main select')).to be_empty
      expect(response.body).not_to include('Justificatif à ajouter', 'Choisir un justificatif')
    end

    # OOTS-439 CA5: one row per requirement left to add, and their tally.
    it 'lists the catalogue less the cards of the procedure, and tallies it' do
      get documents_path

      offered = rows.map { |row| row.at_css('input[name=requirement]')['value'] }
      expect(offered).to include(added_requirement)
      expect(offered).not_to include(first_requirement, second_requirement)
      expect(offered.size).to eq(Directories::Catalogue.new.requirements.size - 2)
      expect(addition.at_css('#decompte-exigences').text).to eq("#{offered.size} résultats")
    end

    # OOTS-439 CA6: alphabetical, whatever the case.
    it 'orders the rows by name, whatever the case' do
      get documents_path

      expect(names).to eq(names.sort_by(&:downcase))
      expect(names.index('(TEST) Test Requirement')).to be < names.index('Proof of absence of criminal record')
      expect(names.index('Proof of birth of child')).to eq(names.index('Proof of birth') + 1)
    end

    # OOTS-439 CA7: the whole name, in the language the directory publishes it.
    it 'names each row in full, in the language of its name' do
      get documents_path

      long = 'Proof of vehicle registration Part I (with the optional II.6 C.2 vehicle owner information included)'
      expect(name_of(long)['lang']).to eq('en')
    end

    # OOTS-439 CA7: a requirement the directory gives no name goes by its UUID.
    it 'names a requirement by its UUID when the directory gives it no name' do
      nameless = Requirement.new(id: "https://sr.acc.oots.tech.ec.europa.eu/requirements/#{birth_requirement}")
      allow(Directories::Catalogue).to receive(:new).and_return(instance_double(Directories::Catalogue, requirements: [nameless]))

      get documents_path

      expect(name_of(birth_requirement)['lang']).to be_nil
    end

    # OOTS-439 CA8: a button per row, named in full, posting its requirement.
    it 'gives each row a button named after its requirement, which posts it' do
      get documents_path

      row = rows.find { |candidate| candidate.at_css('.entry__name').text == 'Proof of birth' }
      button = row.at_css('form button')
      expect(button.text.squish).to eq('Ajouter')
      expect(button['aria-label']).to eq('Ajouter Proof of birth')
      expect(row.at_css('form')['action']).to eq(cards_path)
      expect(row.at_css('form')['method']).to eq('post')
      expect(row.at_css('input[name=requirement]')['value']).to eq(birth_requirement)
    end

    # OOTS-439 CA9, CA10: a list the keyboard reaches by its name, and the
    # sentence said when nothing matches, hidden while a row stands.
    it 'names the list for assistive technologies, and holds the sentence of an empty search' do
      get documents_path

      list = addition.at_css('#exigences-a-ajouter')
      expect(list['tabindex']).to eq('0')
      expect(list['aria-label']).to eq('Exigences à ajouter')
      empty = addition.at_css('#aucune-exigence')
      expect(empty.text).to eq("Aucune exigence ne correspond. Les noms viennent de l'annuaire européen, en anglais.")
      expect(empty['hidden']).not_to be_nil
    end

    # OOTS-439 CA12.
    it 'says it all in English on a page read in English' do
      get documents_path(locale: 'en')
      follow_redirect! if response.redirect?

      expect(addition.ancestors('section').first.at_css('h2 button').text.squish).to eq('Add another evidence')
      expect(addition.at_css('input[type=search]')['placeholder']).to eq('Search for a requirement')
      expect(addition.at_css('#exigences-a-ajouter')['aria-label']).to eq('Requirements to add')
      expect(addition.at_css('#aucune-exigence').text)
        .to eq('No requirement matches. The names come from the European directory, in English.')
      button = rows.find { |row| row.at_css('.entry__name').text == 'Proof of birth' }.at_css('button')
      expect(button.text.squish).to eq('Add')
      expect(button['aria-label']).to eq('Add Proof of birth')
    end

    context 'when the Evidence Broker lists nothing for the procedure' do
      let(:procedure) { 'U1' }

      it 'says so, and offers the whole catalogue' do
        get documents_path

        expect(response.parsed_body.css('main').text).to include("Les annuaires européens n'ont listé aucun justificatif")
        expect(rows.size).to eq(Directories::Catalogue.new.requirements.size)
      end
    end

    # CA11: the catalogue costs the choice and nothing else.
    it 'stands without the choice when the catalogue cannot be read, and logs why' do
      stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
        .with(query: hash_excluding('procedure-id' => 'T1')).to_timeout
      stub_procedure_requirements('T1', 'eb_requirements_t1_fr')
      stub_directory('eb', 'evidence-types-by-requirement', 'eb_requirements_empty')
      allow(Rails.logger).to receive(:warn).and_call_original

      get documents_path

      expect(response).to have_http_status(:ok)
      expect(cards.size).to eq(2)
      expect(addition).to be_nil
      expect(response.parsed_body.css('main .fr-accordion')).to be_empty
      expect(response.parsed_body.css('main').text).not_to include('Ajouter un autre justificatif')
      expect(Rails.logger).to have_received(:warn).with(/Catalogue de l'Evidence Broker illisible/)
    end

    # CA11: the log is read by whoever runs the deployment, whatever language
    # the page that wrote it was read in.
    it 'logs in French a failure met on a page read in English' do
      stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
        .with(query: hash_excluding('procedure-id' => 'T1')).to_timeout
      stub_procedure_requirements('T1', 'eb_requirements_t1_fr')
      stub_directory('eb', 'evidence-types-by-requirement', 'eb_requirements_empty')
      allow(Rails.logger).to receive(:warn).and_call_original

      get documents_path(locale: 'en')
      follow_redirect!

      expect(response.parsed_body.at_css('html')['lang']).to eq('en')
      expect(Rails.logger).to have_received(:warn).with(/Catalogue de l'Evidence Broker illisible/)
    end
  end

  # CA7: a card like the others, under those of the procedure, with a cross.
  describe 'POST /admin/demo/v2.0/T1/cartes' do
    # OOTS-395 RG7: a request card like the others, asking outside the
    # procedure, its cross outside the frame.
    it 'adds the card under those of the procedure, outside it, with a cross of its own' do
      post cards_path, params: { requirement: added_requirement }

      expect(response).to redirect_to(documents_path(anchor: "exigence-#{added_requirement}"))
      get documents_path

      expect(cards.map { |card| card.parent['id'] }).to eq(["exigence-#{first_requirement}", "exigence-#{second_requirement}", "exigence-#{added_requirement}"])
      expect(cards.last['requirement']).to eq(requirement_uri(added_requirement))
      expect(cards.pluck('requirement-outside-procedure')).to eq([nil, nil, 'true'])
      expect(cards.map { |card| card.parent.css('button').map { |button| button['title'] } })
        .to eq([[], [], ['Retirer ce document']])
      expect(cards.last.parent.at_css('button').text.squish).to eq('Retirer ce document')
      expect(rows.map { |row| row.at_css('input[name=requirement]')['value'] }).not_to include(added_requirement)
      carried = response.parsed_body.at_css("main #exigences-a-ajouter > li[data-requirement='#{added_requirement}']")
      expect(carried.attributes.keys).to include('hidden', 'data-carried')
    end

    # The row of an added card keeps its alphabetical place, hidden: the cross
    # shows it again there.
    it 'keeps the row of an added requirement in alphabetical order, hidden' do
      post cards_path, params: { requirement: birth_requirement }
      get documents_path

      every_name = response.parsed_body.css('main #exigences-a-ajouter > li .entry__name').map(&:text)
      expect(every_name).to eq(every_name.sort_by(&:downcase))
      expect(every_name).to include('Proof of birth')
      expect(names).not_to include('Proof of birth')
    end

    # Asked by the page's script: the added card alone, which it splices under
    # the others rather than reloading every card.
    it 'answers the added card alone when the page asks for it, marked as a fragment' do
      post cards_path, params: { requirement: added_requirement, fragment: '1' }

      expect(response).to have_http_status(:ok)
      expect(response.headers['Deferred-Fragment']).to eq('1')
      expect(response.body).not_to include('<html')
      fragment = Nokogiri::HTML.fragment(response.body)
      expect(fragment.at_css('div')['id']).to eq("exigence-#{added_requirement}")
      card = fragment.at_css('oots-request-card')
      expect(card['requirement']).to eq(requirement_uri(added_requirement))
      expect(card['procedure']).to eq('T1')
      expect(card['requirement-outside-procedure']).to eq('true')
      expect(fragment.at_css('button').text.squish).to eq('Retirer ce document')
    end

    # Neither is a card to splice in: the script follows the redirect.
    it 'redirects without the fragment header when the catalogue no longer holds the requirement' do
      allow(Rails.logger).to receive(:warn).and_call_original

      post cards_path, params: { requirement: '12345678-1234-1234-1234-123456789012', fragment: '1' }

      expect(response).to redirect_to(documents_path)
      expect(response.headers['Deferred-Fragment']).to be_nil
    end

    it 'redirects without the fragment header when the catalogue cannot be read' do
      stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
        .with(query: hash_excluding('procedure-id' => 'T1')).to_timeout
      allow(Rails.logger).to receive(:warn).and_call_original

      post cards_path, params: { requirement: added_requirement, fragment: '1' }

      expect(response).to redirect_to(documents_path)
      expect(response.headers['Deferred-Fragment']).to be_nil
    end

    # A card already there is no card to splice in: the script follows the
    # redirect, as the form would.
    it 'sends the page back to the card it already carries, even when asked for a fragment' do
      post cards_path, params: { requirement: added_requirement }
      post cards_path, params: { requirement: added_requirement, fragment: '1' }

      expect(response).to redirect_to(documents_path(anchor: "exigence-#{added_requirement}"))
      expect(response.headers['Deferred-Fragment']).to be_nil
    end

    # The form was rendered while the catalogue answered; the click may land
    # after it stopped.
    it 'sends the operator back to the page when the catalogue cannot be read, and logs why' do
      stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
        .with(query: hash_excluding('procedure-id' => 'T1')).to_timeout
      allow(Rails.logger).to receive(:warn).and_call_original

      post cards_path, params: { requirement: added_requirement }

      expect(response).to redirect_to(documents_path)
      expect(Demo::Card.added(journey_id)).to be_empty
      expect(Rails.logger).to have_received(:warn).with(/Catalogue de l'Evidence Broker illisible/)
    end

    # No row sends an empty requirement; a submission that carries none adds
    # nothing.
    it 'adds nothing when no requirement is sent' do
      post cards_path, params: { requirement: '' }

      expect(response).to redirect_to(documents_path)
      expect(Demo::Card.added(journey_id)).to be_empty
    end

    # The catalogue changed since the page was rendered: nothing is added, and
    # the log says which requirement.
    it 'adds nothing of a requirement the catalogue no longer holds, and logs it' do
      allow(Rails.logger).to receive(:warn).and_call_original

      post cards_path, params: { requirement: '12345678-1234-1234-1234-123456789012' }

      expect(response).to redirect_to(documents_path)
      expect(Demo::Card.added(journey_id)).to be_empty
      expect(Rails.logger).to have_received(:warn).with(/12345678-1234-1234-1234-123456789012/)
    end

    # No form renders a value that is no UUID, and no directory is asked about it.
    it 'refuses a value that is no UUID, asking no directory' do
      post cards_path, params: { requirement: '../x' }

      expect(response).to have_http_status(:unprocessable_content)
      expect(Demo::Card.added(journey_id)).to be_empty
      expect(a_request(:get, %r{/eb/rest/search})).not_to have_been_made
    end

    # RG9: one card per requirement, whichever added it; a resubmission lands
    # on the card already there.
    it 'adds no second card of a requirement the page already carries' do
      get documents_path
      post cards_path, params: { requirement: first_requirement }

      expect(response).to redirect_to(documents_path(anchor: "exigence-#{first_requirement}"))

      post cards_path, params: { requirement: added_requirement }
      post cards_path, params: { requirement: added_requirement }

      expect(response).to redirect_to(documents_path(anchor: "exigence-#{added_requirement}"))
      get documents_path
      expect(cards.map { |card| card.parent['id'] }).to eq(["exigence-#{first_requirement}", "exigence-#{second_requirement}", "exigence-#{added_requirement}"])
    end
  end

  # CA10: taking a card off touches no exchange, and the card added again
  # resumes on the exchanges it opened.
  describe 'DELETE /admin/demo/v2.0/T1/cartes/:exigence' do
    before do
      get documents_path
      post cards_path, params: { requirement: added_requirement }
      registered_request('echange-ajoute', journey_id:, requirement_uuid: added_requirement)
    end

    it 'takes the card off, leaving its request and asking the contract nothing' do
      delete card_path(added_requirement)

      expect(response).to redirect_to(documents_path)
      get documents_path
      expect(response.parsed_body.css("main #exigence-#{added_requirement}")).to be_empty
      expect(Demo::Request.where(requirement_uuid: added_requirement).count).to eq(1)
      expect(a_request(:any, %r{/api/v1/evidence_requests})).not_to have_been_made
    end

    it 'brings it back on the exchange it opened, when added again' do
      delete card_path(added_requirement)
      post cards_path, params: { requirement: added_requirement }
      get documents_path

      expect(response.parsed_body.at_css("main #exigence-#{added_requirement} oots-request-card")['exchange']).to eq('echange-ajoute')
    end

    # Asked by the page's script, which shows again the row it already holds.
    it 'answers nothing but the fragment header when the page asks for it' do
      delete card_path(added_requirement), params: { fragment: '1' }

      expect(response).to have_http_status(:no_content)
      expect(response.headers['Deferred-Fragment']).to eq('1')
      expect(Demo::Card.where(requirement_uuid: added_requirement)).to be_empty
    end

    it 'leaves the cards of the procedure where they are' do
      delete card_path(first_requirement)

      get documents_path
      expect(response.parsed_body.css("main #exigence-#{first_requirement}")).to be_present
    end
  end

  # CA5: a new identification opens a journey without the added cards, under
  # the procedure of the page it left from.
  it 'opens the next journey without them, under the procedure it departs from' do
    get documents_path
    post cards_path, params: { requirement: added_requirement }

    identify_demo_user(procedure: 'R1')

    expect(response).to redirect_to(admin_demo_documents_path(version: 'v2.0', procedure: 'R1'))
    expect(Demo::Card.where(requirement_uuid: added_requirement)).to be_empty
  end

  def documents_path(**) = admin_demo_documents_path(version: 'v2.0', procedure:, **)

  def cards_path = admin_demo_cards_path(version: 'v2.0', procedure:)

  def card_path(uuid) = admin_demo_card_path(requirement: uuid, version: 'v2.0', procedure:)

  # « Proof of birth », which the catalogue holds and `T1` does not list.
  def birth_requirement = 'df81cba1-1936-46fe-ad4b-53254b79bf55'

  def addition = response.parsed_body.at_css('main #ajout-exigence')

  def rows = response.parsed_body.css('main #exigences-a-ajouter > li:not([data-carried])')

  def names = rows.map { |row| row.at_css('.entry__name').text }

  def name_of(text) = rows.map { |row| row.at_css('.entry__name') }.find { |name| name.text == text }

  def cards = response.parsed_body.css('main oots-request-card')

  def journey_id = Demo::Journey.from_session(session[:demo_journey]).id

  # The first query of the Evidence Broker under one procedure, told apart from
  # the catalogue, which asks it with no procedure at all.
  def stub_procedure_requirements(code, fixture)
    body, headers = common_services_answer(fixture)

    stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
      .with(query: hash_including('queryId' => a_string_including('requirements-by-procedure'), 'procedure-id' => code))
      .to_return(body:, headers:)
  end
end
