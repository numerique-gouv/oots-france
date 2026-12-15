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
    stub_procedure_requirements('U1', 'eb_requirements_vides')
    stub_directory('eb', 'evidence-types-by-requirement', 'eb_requirements_vides')
    stub_directory('eb', 'evidence-types-by-requirement', 'eb_evidence_types_fi', country: 'FI')
    stub_directory('dsd', 'dataservices-by-evidencetype', 'dsd_data_services_fi')
  end

  # CA6: under the cards of the procedure, every requirement of the catalogue
  # less those the page carries, named as the directory names them.
  describe 'the choice of a card to add' do
    it 'offers the catalogue less the cards of the procedure, under them' do
      get documents_path

      expect(response.parsed_body.css('main h2').map { |heading| heading.text.squish }).to include('Ajouter un autre justificatif')
      # Said off screen only: the heading already says what the list offers.
      expect(added_label.text.squish).to eq('Justificatif à ajouter')
      expect(added_label['class']).to include('fr-sr-only')
      offered = options.pluck('value')
      expect(offered).to include(added_requirement)
      expect(offered).not_to include(first_requirement, second_requirement)
      expect(options.find { |option| option['value'] == added_requirement }.text).to eq('(TEST) Test Requirement')
      expect(response.parsed_body.at_css("main form[action='#{cards_path}'] [type=submit]")['value']).to eq('Ajouter')
    end

    context 'when the Evidence Broker lists nothing for the procedure' do
      let(:procedure) { 'U1' }

      it 'says so, and offers the whole catalogue' do
        get documents_path

        expect(response.parsed_body.css('main').text).to include("Les annuaires européens n'ont listé aucun justificatif")
        expect(options.size).to eq(Directories::Catalogue.new.requirements.size + 1)
      end
    end

    # CA11: the catalogue costs the choice and nothing else.
    it 'stands without the choice when the catalogue cannot be read, and logs why' do
      stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
        .with(query: hash_excluding('procedure-id' => 'T1')).to_timeout
      stub_procedure_requirements('T1', 'eb_requirements_t1_fr')
      stub_directory('eb', 'evidence-types-by-requirement', 'eb_requirements_vides')
      allow(Rails.logger).to receive(:warn).and_call_original

      get documents_path

      expect(response).to have_http_status(:ok)
      expect(cards.size).to eq(2)
      expect(added_label).to be_nil
      expect(Rails.logger).to have_received(:warn).with(/Catalogue de l'Evidence Broker illisible/)
    end

    # CA11: the log is read by whoever runs the deployment, whatever language
    # the page that wrote it was read in.
    it 'logs in French a failure met on a page read in English' do
      stub_request(:get, "#{DirectoryStubs::ACCEPTANCE}/eb/rest/search")
        .with(query: hash_excluding('procedure-id' => 'T1')).to_timeout
      stub_procedure_requirements('T1', 'eb_requirements_t1_fr')
      stub_directory('eb', 'evidence-types-by-requirement', 'eb_requirements_vides')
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
      expect(options.pluck('value')).not_to include(added_requirement)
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

    # The list opens on an empty, required option; a submission that still
    # chose nothing adds nothing.
    it 'opens the list on nothing chosen, and adds nothing when nothing is chosen' do
      get documents_path

      expect(options.first).to have_attributes(text: 'Choisir un justificatif')
      expect(options.first.to_h).to include('value' => '', 'disabled' => 'disabled', 'selected' => 'selected')
      expect(response.parsed_body.at_css('main select#exigence-a-ajouter')['required']).to be_present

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

  def added_label = response.parsed_body.at_css("main label[for='exigence-a-ajouter']")

  def options = response.parsed_body.css('main select#exigence-a-ajouter option')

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
