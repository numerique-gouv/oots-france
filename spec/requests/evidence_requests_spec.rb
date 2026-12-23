require 'rails_helper'

RSpec.describe 'POST /api/v1/evidence_requests' do
  let(:parameters) { { procedureCode: ProcedureCode::SYSTEM_CHECK, countryCode: 'FR' } }
  let(:requester) { build(:evidence_requester) }
  let(:exchange) { create(:exchange) }
  let(:fetch_result) { Interactor::Context.build(exchange:) }

  before do
    allow(Settings).to receive(:evidence_request_enabled?).and_return(true)
    allow(EvidenceRequest::Authenticate).to receive(:call)
      .and_return(Interactor::Context.build(requester:, beneficiary: build(:natural_person)))
    allow(EvidenceRequest::Fetch).to receive(:call).and_return(fetch_result)
  end

  # The answer is not something a request can sit and wait for, so the caller
  # is told the exchange was accepted and under which identifier.
  it 'accepts at once, without waiting for the gateway' do
    demand(parameters)

    expect(response).to have_http_status(:accepted)
    expect(response.parsed_body).to include(
      'exchange' => exchange.exchange_id, 'conversation' => exchange.conversation_id, 'status' => 'pending',
    )
  end

  it 'asks on behalf of the requester and for the beneficiary the token names' do
    demand(parameters)

    expect(EvidenceRequest::Authenticate).to have_received(:call).with(hash_including(token: 'un-jeton'))
    expect(EvidenceRequest::Fetch).to have_received(:call)
      .with(hash_including(requester:, beneficiary: an_instance_of(NaturalPerson)))
  end

  # CA2 of OOTS-438: what the token says of the fake FranceConnect+ reaches
  # the exchange `OpenExchange` opens.
  it 'passes on whether the token says the fake FranceConnect+ attested the beneficiary' do
    allow(EvidenceRequest::Authenticate).to receive(:call)
      .and_return(Interactor::Context.build(requester:, beneficiary: build(:natural_person), fake_france_connect: true))

    demand(parameters)

    expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(fake_france_connect: true))
  end

  describe 'the feature flag' do
    # Unchanged: the system is not accredited, and the querying stays shut in
    # production until it is.
    it 'answers 501 under its own code when the querying is not enabled, before anything is opened' do
      allow(Settings).to receive(:evidence_request_enabled?).and_return(false)

      demand(parameters)

      expect(response).to have_http_status(:not_implemented)
      expect(response.parsed_body).to include('code' => 'service_closed', 'error' => be_present)
      expect(EvidenceRequest::Authenticate).not_to have_received(:call)
    end

    # CA4 of OOTS-388: refused before any token is read, on every route.
    {
      'POST /api/v1/evidence_requests' => [:post, '/api/v1/evidence_requests'],
      'POST /api/v1/evidence_requests/:exchange_id/preview' => [:post, '/api/v1/evidence_requests/%<id>s/preview'],
      'GET /api/v1/evidence_requests/:exchange_id' => [:get, '/api/v1/evidence_requests/%<id>s'],
      'GET /api/v1/evidence_requests/:exchange_id/document' => [:get, '/api/v1/evidence_requests/%<id>s/document'],
    }.each do |route, (verb, path)|
      it "writes the refusal of #{route} to the application log, not to the exchange log" do
        allow(Settings).to receive(:evidence_request_enabled?).and_return(false)

        lines = turned_away_lines do
          expect { send(verb, format(path, id: exchange.exchange_id), headers: bearer('un-jeton')) }
            .not_to change(AuditEvent, :count)
        end

        expect(response).to have_http_status(:not_implemented)
        expect(lines.sole).to include('service_closed', verb.to_s.upcase)
      end
    end
  end

  # OOTS-388: a refusal pronounced before the token is opened and spent names
  # nobody, and an anonymous caller would fill the exchange log with as many as
  # it pleased.
  describe 'what it refuses before authentication' do
    # CA1.
    it 'refuses a call without a token, writing it to the application log alone' do
      lines = turned_away_lines do
        expect { demand(parameters, token: nil) }.not_to change(AuditEvent, :count)
      end

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body['code']).to eq('invalid_token')
      expect(response.parsed_body['error']).to eq(I18n.t('controllers.renders_contract_refusals.token_missing'))
      expect(response.headers['WWW-Authenticate']).to eq('Bearer')
      expect(lines.sole).to eq(LogLine.t('controllers.renders_contract_refusals.turned_away',
        code: 'invalid_token', verb: 'POST', path: '/api/v1/evidence_requests',
        reason: I18n.t('controllers.renders_contract_refusals.token_missing')))
    end

    # CA6: the sentence the caller reads, and neither the token nor the body.
    it 'writes neither the token nor the body of an unreadable request' do
      token = requester_token
      lines = turned_away_lines do
        post '/api/v1/evidence_requests', params: '{pas du json', headers: bearer(token).merge('Content-Type' => 'application/json')
      end

      expect(lines.sole).to include(I18n.t('controllers.renders_contract_refusals.unreadable_body'))
      expect(lines.sole).not_to include(token, 'pas du json')
    end
  end

  describe 'what it refuses' do
    # The gateway refusing is a failure upstream of the caller: blaming them
    # with a 422 would send them looking in the wrong place.
    it 'reports a gateway refusal as 502, not as the caller fault' do
      allow(EvidenceRequest::Fetch).to receive(:call).and_return(failure(:gateway_refused, 'connexion refusée'))

      demand(parameters)

      expect(response).to have_http_status(:bad_gateway)
    end

    # The cause the gateway gave, and neither its status nor its address: the
    # caller and the journal read the same sentence.
    it 'hands the caller and the journal the cause of a gateway refusal' do
      cause = submission_refusal.message
      allow(EvidenceRequest::Fetch).to receive(:call).and_return(failure(:gateway_refused, cause))

      demand(parameters)

      expect(response).to have_http_status(:bad_gateway)
      expect(response.parsed_body['error']).to include(*refusal_cause)
      expect(response.parsed_body['error']).not_to include('status 500')
      expect(AuditEvent.last).to have_attributes(event_type: 'request_refused', detail: response.parsed_body['error'])
    end

    # A central directory that is down is upstream of the caller in the same
    # way.
    it 'reports a directory that cannot be reached as 502 too' do
      allow(EvidenceRequest::Fetch).to receive(:call)
        .and_return(failure(:common_services_refused, 'Annuaire injoignable.'))

      demand(parameters)

      expect(response).to have_http_status(:bad_gateway)
    end

    # A directory publishing an entry the rules refuse is no more the caller's
    # doing than one that is down — the difference between the two is what the
    # journal keeps, not what the status says.
    it 'reports an entry a directory published against the rules as 502 too' do
      allow(EvidenceRequest::Fetch).to receive(:call)
        .and_return(failure(:invalid_directory_entry, "L'exigence annoncée par l'annuaire : …"))

      demand(parameters)

      expect(response).to have_http_status(:bad_gateway)
    end

    # A directory that returned an access point contradicting the `specification`
    # filter the query carried is the same kind of upstream fault.
    it 'reports an access point that does not speak our version as 502 too' do
      allow(EvidenceRequest::Fetch).to receive(:call)
        .and_return(failure(:unsupported_specification,
          "Le point d'accès AP_DE_01 annonce oots-edm:v1.2, et non oots-edm:v2.0 : la requête n'est pas émise."))

      demand(parameters)

      expect(response).to have_http_status(:bad_gateway)
      expect(response.parsed_body['error']).to include('oots-edm:v1.2', 'oots-edm:v2.0')
    end

    # Neither 422 nor 502: a message this deployment cannot build is upstream of
    # nobody, and a 422 would send the caller correcting a request that was
    # never in question. Structured all the same, so the failure reaches them as
    # an answer they can read rather than as an unhandled exception.
    it 'reports a configuration it cannot build a message from as a structured 500' do
      allow(EvidenceRequest::Fetch).to receive(:call)
        .and_return(failure(:invalid_configuration, 'La configuration de cette installation ne permet pas de construire la requête : Le requêteur : …'))

      demand(parameters)

      expect(response).to have_http_status(:internal_server_error)
      expect(response.parsed_body).to include('error' => /cette installation/)
    end

    # A refusal here produces no ebMS message at all, so the gateway holds no
    # trace of it — and article 17 asks for the errors as much as the exchanges.
    it 'journals the refusal, which no gateway log would hold' do
      allow(EvidenceRequest::Fetch).to receive(:call).and_return(failure(:no_provider, 'Aucun fournisseur'))

      demand(parameters)

      expect(AuditEvent.last).to have_attributes(
        event_type: 'request_refused',
        evidence_requester_id: requester.id,
        procedure_code: parameters[:procedureCode],
        country_code: parameters[:countryCode],
        detail: 'Aucun fournisseur',
      )
    end
  end

  # Chapter 1 §4.2 leaves the interface a member state's front end calls to that
  # member state — « they are only used internally in Member State systems » —
  # so the name and the shape of this parameter are ours. Its value is the
  # requirement identifier the Evidence Broker publishes, the Semantic
  # Repository URL entire, which is also what the second Evidence Broker query
  # of chapter 3.2.4 §4.3 takes.
  describe 'the requirement the caller may name' do
    let(:requirement) { 'https://sr.acc.oots.tech.ec.europa.eu/requirements/2d21a531-d30e-4e30-9e5e-b53d6aedb30b' }

    it 'passes on the one it was given' do
      demand(parameters.merge(requirementId: requirement))

      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(requirement_id: requirement))
    end

    # Optional throughout: a caller naming none is answered the first
    # requirement the country publishes for.
    it 'names none when the caller named none' do
      demand(parameters)

      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(requirement_id: nil))
    end

    # What the caller can correct is a 422, and the reason has to name the value
    # they would correct: the contract does not vet the shape of the identifier,
    # so an unknown one is the only refusal there is.
    it 'refuses one the procedure does not rest on, naming it' do
      allow(EvidenceRequest::Fetch).to receive(:call)
        .and_return(failure(:unknown_requirement, "L'exigence « #{requirement} » n'est pas une exigence de la démarche"))

      demand(parameters.merge(requirementId: requirement))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['error']).to include(requirement)
    end
  end

  # RG6 of OOTS-263: the evidence type the screens of the demonstration name,
  # the whole identifier the Evidence Broker publishes, like `requirementId`.
  describe 'the evidence type the caller may name' do
    let(:type) { 'https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/AT/198ab7cc-0000' }

    it 'passes on the one it was given' do
      demand(parameters.merge(evidenceTypeId: type))

      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(evidence_type_id: type))
    end

    it 'names none when the caller named none' do
      demand(parameters)

      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(evidence_type_id: nil))
    end

    it 'refuses one the country does not publish as the caller fault, and journals it' do
      allow(EvidenceRequest::Fetch).to receive(:call)
        .and_return(failure(:unknown_evidence_type, "Le type de justificatif « #{type} » n'est pas publié"))

      demand(parameters.merge(evidenceTypeId: type))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['error']).to include(type)
      expect(AuditEvent.find_by(event_type: 'request_refused').detail).to include(type)
    end
  end

  # RG9 of OOTS-269: the user's answers to the questions a `DSD:ERR:0005` asks,
  # which only the screens of the demonstration set.
  describe 'the provider classifications the caller may answer' do
    let(:answer) { { '1254f10f-406e-4f28-b1ba-d107b93fa264' => 'TC03' } }

    it 'passes on the answers it was given, by classification' do
      demand(parameters.merge(providerClassification: answer))

      expect(EvidenceRequest::Fetch).to have_received(:call)
        .with(hash_including(provider_classification_answers: answer))
    end

    it 'passes none when the caller answered none' do
      demand(parameters)

      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(provider_classification_answers: {}))
    end

    # An answer may describe the subject, as the token does.
    it 'filters the answers from the request log' do
      demand(parameters.merge(providerClassification: { answer.keys.first => 'AB123456' }))

      expect(request.filtered_parameters.to_s).not_to include('AB123456')
    end

    # `R-EDM-REQ-C023` (FATAL) refuses an empty value, and an answer that is
    # no value at all is no answer.
    it 'refuses a blank answer, or one that is no value, before calling anything' do
      demand(parameters.merge(providerClassification: { answer.keys.first => ' ' }))
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('provider_classification_invalid')

      demand(parameters.merge(providerClassification: 'TC03'))
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('provider_classification_invalid')

      expect(EvidenceRequest::Fetch).not_to have_received(:call)
    end

    # `R-EDM-REQ-C019` (FATAL) would refuse the slot further on.
    it 'refuses an answer not named by a UUID, before calling anything' do
      demand(parameters.merge(providerClassification: { 'test-case' => 'TC03' }))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('provider_classification_invalid')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
    end

    # The caller was never asked the question, so it has nothing to correct.
    it 'reports a question the directory still waits on as 502, under its own name' do
      allow(EvidenceRequest::Fetch).to receive(:call)
        .and_return(failure(:provider_classification_required, "L'annuaire attend une précision"))

      demand(parameters)

      expect(response).to have_http_status(:bad_gateway)
      expect(AuditEvent.find_by(event_type: 'request_refused').detail).to include('précision')
    end
  end

  # RG11 and RG12 of OOTS-253: the parameter the screens of the demonstration
  # set to ask for a requirement the Evidence Broker does not tie to the
  # procedure.
  describe 'a requirement asked for outside its procedure' do
    let(:requirement) { 'https://sr.acc.oots.tech.ec.europa.eu/requirements/2d21a531-d30e-4e30-9e5e-b53d6aedb30b' }
    let(:outside) { parameters.merge(procedureCode: 'T1', requirementId: requirement, requirementOutsideProcedure: true) }

    it 'passes the flag on' do
      demand(outside)

      expect(EvidenceRequest::Fetch).to have_received(:call)
        .with(hash_including(outside_procedure: true, requirement_id: requirement, procedure_code: 'T1'))
    end

    it 'leaves it down when the caller does not set it' do
      demand(parameters)

      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(outside_procedure: false))
    end

    it 'refuses it without a requirement to start from, before calling anything' do
      demand(outside.except(:requirementId))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('parameter_missing')
      expect(response.parsed_body['error']).to include('requirementId')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
      expect(AuditEvent.last).to have_attributes(event_type: 'request_refused')
    end

    # `R-EDM-REQ-C003` (FATAL): nothing vets the code once the first query of the
    # Evidence Broker is skipped, so the contract does, before anything is
    # decrypted or asked of a directory.
    it 'refuses a code neither the list nor the system check is, before calling anything' do
      demand(outside.merge(procedureCode: 'Z9'))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('unknown_procedure')
      expect(response.parsed_body['error']).to include('Procedures')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
      expect(AuditEvent.last).to have_attributes(event_type: 'request_refused', procedure_code: 'Z9')
    end

    it 'reports the refusals of the Evidence Broker as the caller fault, naming the requirement' do
      allow(EvidenceRequest::Fetch).to receive(:call)
        .and_return(failure(:unknown_requirement, "Exigence « #{requirement} » inconnue de l'Evidence Broker"))

      demand(outside)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['error']).to include(requirement)
    end
  end

  # Chapter 4.4 lets the Procedure Portal assign the conversation identifier, so
  # that two requests can be said to be one user's.
  describe 'the conversation the caller may name' do
    it 'passes on the one it was given' do
      demand(parameters.merge(conversationId: '5fe50e16-d6b8-4005-b5ec-0ab097f34448'))

      expect(EvidenceRequest::Fetch).to have_received(:call)
        .with(hash_including(conversation_id: '5fe50e16-d6b8-4005-b5ec-0ab097f34448'))
    end

    it 'leaves it to be minted when the caller names none' do
      demand(parameters)

      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(conversation_id: nil))
    end

    # `R-EDM-ebMS-017` is FATAL, and the value would travel in the header of
    # every message of this exchange. Refused before anything is decrypted or
    # any directory called.
    it 'refuses one that is not a UUID, before calling anything' do
      demand(parameters.merge(conversationId: 'pas-un-uuid'))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('conversation_invalid')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
    end

    # Refused by a `before_action` rather than by a failed interactor, which is
    # exactly how a refusal escapes being journalled if nobody looks.
    it 'journals that refusal, which no gateway log would hold' do
      demand(parameters.merge(conversationId: 'pas-un-uuid'))

      expect(AuditEvent.sole).to have_attributes(
        event_type: 'request_refused', evidence_requester_id: requester.id,
        country_code: parameters[:countryCode], detail: I18n.t('evidence_requests.conversation_invalid'),
      )
    end
  end

  # Optional, for the screens of the demonstration: one per line.
  describe 'the line the caller may ask for' do
    it 'passes on the one it was given' do
      demand(parameters.merge(specification: 'oots-edm:v1.2'))

      expect(EvidenceRequest::Fetch).to have_received(:call)
        .with(hash_including(requested_specification: EdmSpecification::V1_2))
    end

    it 'asks for none when the caller named none' do
      demand(parameters)

      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(requested_specification: nil))
    end

    # The caller asked for what the access point does not announce: theirs to
    # correct, where `unsupported_specification` is the correspondent's.
    it 'reports a line the access point does not announce as the caller fault' do
      allow(EvidenceRequest::Fetch).to receive(:call)
        .and_return(failure(:unannounced_specification,
          "Le point d'accès AP_DE_01 annonce oots-edm:v2.0 ; la version demandée, oots-edm:v1.2, n'en est pas."))

      demand(parameters.merge(specification: 'oots-edm:v1.2'))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['error']).to include('oots-edm:v1.2', 'oots-edm:v2.0')
    end

    %w[oots-edm:v1.0 2.0].each do |value|
      it "refuses #{value} before calling anything, and journals it" do
        demand(parameters.merge(specification: value))

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body['error']).to include('oots-edm:v2.0', 'oots-edm:v1.2')
        expect(EvidenceRequest::Fetch).not_to have_received(:call)
        expect(AuditEvent.sole).to have_attributes(event_type: 'request_refused')
      end
    end
  end

  # `R-EDM-REQ-C033` (FATAL) holds the `sdg:Format` of a request to the
  # `OOTSMediaTypes` list, and chapter 4.5.1 §3.5 leaves the distribution to the
  # Evidence Requester.
  describe 'the format the caller may name' do
    it 'passes on the one it was given' do
      demand(parameters.merge(format: 'application/json'))

      expect(response).to have_http_status(:accepted)
      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(requested_format: 'application/json'))
    end

    it 'asks for none when the caller named none' do
      demand(parameters)

      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(requested_format: nil))
    end

    it 'refuses a format outside the list before calling anything, and journals it' do
      demand(parameters.merge(format: 'text/plain'))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('format_invalid')
      expect(response.parsed_body['error']).to include('application/json', 'image/svg+xml')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
      expect(AuditEvent.sole).to have_attributes(event_type: 'request_refused')
    end

    # `permit` drops an array: read as absent, it would fall back on the default.
    it 'refuses a format named as a list' do
      demand(parameters.merge(format: ['application/json']))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('parameter_invalid')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
    end

    it 'reports a format the directory does not publish as the caller fault' do
      allow(EvidenceRequest::Fetch).to receive(:call)
        .and_return(failure(:format_not_published, 'Le format « application/json » n’est pas publié'))

      demand(parameters.merge(format: 'application/json'))

      expect(response).to have_http_status(:unprocessable_content)
      expect(AuditEvent.sole).to have_attributes(event_type: 'request_refused')
    end

    # Chapter 1 §4.2 leaves any format transformation to the portal, which plans
    # one knowing what it will be handed — named or retained by default.
    it 'answers the format the exchange requested' do
      exchange.update!(request_basis: build(:exchange, :with_request_basis, requested_format: 'application/xml').request_basis)

      demand(parameters.merge(format: 'application/xml'))
      expect(response.parsed_body).to include('format' => 'application/xml')

      register_reader
      read_state(exchange)
      expect(response.parsed_body).to include('format' => 'application/xml')
    end
  end

  # The exchange settles on another connection entirely, so this is where a
  # caller holding the identifier learns how it ended.
  describe 'reading the state back' do
    before { register_reader }

    it 'reports the EDM code a correspondent refused with' do
      exchange.failed!(code: 'EDM:ERR:0004', description: 'Object not found')

      read_state(exchange)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include('status' => 'failed', 'edmErrorCode' => 'EDM:ERR:0004')
    end

    # Chapter 4.5.2: « the Online Procedure Portal may use this information to
    # inform the user to pause the procedure and to return at a later point ».
    # Without the date the portal learns that it gets nothing, never when to
    # come back and ask again.
    it 'reports the date a correspondent announced the evidence for' do
      exchange.deferred!(Time.zone.parse('2026-09-01T08:00:00Z'))

      read_state(exchange)

      expect(response.parsed_body).to include(
        'status' => 'deferred', 'responseAvailableAt' => '2026-09-01T10:00:00+02:00',
      )
    end

    # Chapter 4.10 §2.1, steps 17-18: « The portal should notify the user ».
    it 'reports that no evidence matched, with neither code nor date' do
      exchange.unmatched!

      read_state(exchange)

      expect(response.parsed_body).to include('status' => 'unmatched')
      expect(response.parsed_body).not_to include('edmErrorCode', 'responseAvailableAt')
    end

    # The request never reached the correspondent: no code a server generates
    # describes that, chapter 4.5.3.
    it 'reports a request the access point refused as a failure with no code' do
      exchange.refused_by_access_point!(DeliveryError.new(code: 'EBMS_0003', detail: 'No matching party found'))

      read_state(exchange)

      expect(response.parsed_body).to include('status' => 'failed')
      expect(response.parsed_body).not_to include('edmErrorCode')
    end

    it 'says nothing of a date on an exchange nobody deferred' do
      exchange.delivered!

      read_state(exchange)

      expect(response.parsed_body).not_to have_key('responseAvailableAt')
    end

    # CA1 of OOTS-67: chapter 4.9 §5 has the portal build its launch page from
    # the description, one variant per language.
    it 'reports where the preview is, and how the correspondent describes it' do
      exchange.preview_required!('https://previsualisation.example.si/espace',
        descriptions: [{ 'language' => 'EN', 'text' => 'Check' }, { 'language' => 'FR', 'text' => 'Vérifiez' }])

      read_state(exchange)

      expect(response.parsed_body).to include(
        'status' => 'preview_required',
        'previewLocation' => 'https://previsualisation.example.si/espace',
        'previewDescriptions' => [{ 'language' => 'EN', 'text' => 'Check' }, { 'language' => 'FR', 'text' => 'Vérifiez' }],
      )
    end

    # CA8 and CA10 of OOTS-67: once the second request is out the address is
    # no longer one to send a user to, whatever becomes of the exchange.
    it 'says nothing of the preview once the portal has confirmed it' do
      confirmed = create(:exchange, :preview_confirmed, preview_descriptions: [{ 'language' => 'EN', 'text' => 'x' }])

      read_state(confirmed)

      expect(response.parsed_body).to include('status' => 'sent')
      expect(response.parsed_body.keys).not_to include('previewLocation', 'previewDescriptions')
    end

    it 'answers 404 under its own code for an exchange it never opened' do
      read_state('un-echange-inconnu')

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body).to include('code' => 'unknown_exchange', 'error' => be_present)
    end

    # RG6 of OOTS-349: a reading spends nothing, and the beneficiary token is not asked.
    it 'reads twice under the same call token' do
      token = call_token

      2.times { read_state(exchange, token:) }

      expect(response).to have_http_status(:ok)
      expect(EvidenceRequest::Authenticate).not_to have_received(:call)
    end
  end

  # OOTS-349: the state of an exchange, to the service provider that opened it
  # alone, under a call token it signs.
  describe 'who may read the state' do
    before { register_reader }

    # CA1 of OOTS-349.
    it 'answers the requester that opened the exchange' do
      read_state(exchange)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include('exchange' => exchange.exchange_id)
    end

    # CA2 of OOTS-349.
    it 'answers 404 to another registered requester, as for an exchange never opened' do
      RequesterRegistration.register!(siret: '00000000000003', name: 'Autre mairie', jwks_url: 'https://autre.example/cles',
        delivery_url: 'https://autre.example/reception', procedures: { '00' => nil })

      read_state(exchange, token: call_token(iss: '00000000000003'))

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body['code']).to eq('unknown_exchange')
    end

    # CA3 of OOTS-349.
    it 'answers 404 for an exchange France answers rather than asked' do
      read_state(create(:exchange, :received))

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body['code']).to eq('unknown_exchange')
    end

    # CA4 of OOTS-349.
    it 'answers 401 without a token, challenging for one and saying nothing of the state' do
      read_state(exchange, token: nil)

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body['code']).to eq('invalid_token')
      expect(response.parsed_body.keys).not_to include('status', 'edmErrorCode')
      expect(response.headers['WWW-Authenticate']).to eq('Bearer')
    end

    {
      'expired' => -> { { exp: 1.minute.ago.to_i } },
      'expiring in ten minutes' => -> { { exp: 10.minutes.from_now.to_i } },
      'signed with a key the registration does not publish' => -> { { signing_key: OpenSSL::PKey::EC.generate('prime256v1') } },
      'addressed to another deployment' => -> { { aud: 'https://autre.example' } },
    }.each do |what, claims|
      it "answers 401 to a token #{what}" do
        read_state(exchange, token: call_token(**instance_exec(&claims)))

        expect(response).to have_http_status(:unauthorized)
        expect(response.parsed_body['code']).to eq('invalid_token')
        expect(response.headers['WWW-Authenticate']).to eq('Bearer error="invalid_token"')
      end
    end

    # CA6 of OOTS-349: the beneficiary token is not a call token.
    it 'answers 401 to the beneficiary token' do
      read_state(exchange, token: requester_token)

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body['code']).to eq('invalid_token')
    end

    # CA5 of OOTS-349.
    it 'answers 403 to a SIRET nobody registered' do
      read_state(exchange, token: call_token(iss: '00000000000009'))

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body['code']).to eq('unknown_requester')
    end

    it 'answers 501 when the querying is not enabled, before the token is opened' do
      allow(Settings).to receive(:evidence_request_enabled?).and_return(false)

      read_state(exchange, token: nil)

      expect(response).to have_http_status(:not_implemented)
      expect(response.parsed_body['code']).to eq('service_closed')
    end

    it 'answers 502 when the keys of the requester cannot be read' do
      allow(requester_key_fetcher).to receive(:call).and_raise(Faraday::ConnectionFailed, 'connexion refusée')

      read_state(exchange)

      expect(response).to have_http_status(:bad_gateway)
      expect(response.parsed_body['code']).to eq('requester_keys_unreachable')
    end

    # CA9 of OOTS-404.
    it 'answers 502 when the address of the keys answers a redirection' do
      allow(JwksFetcher).to receive(:new).and_call_original
      stub_request(:get, 'https://mairie.example/cles').to_return(status: 302, headers: { 'Location' => 'https://ailleurs.example/' })

      read_state(exchange)

      expect(response).to have_http_status(:bad_gateway)
      expect(response.parsed_body['code']).to eq('requester_keys_unreachable')
    end

    # CA4 of OOTS-403.
    it 'says the host and the status the address of the keys answered, never the address' do
      allow(JwksFetcher).to receive(:new).and_call_original
      RequesterRegistration.find_by!(siret: '00000000000002').update_column(:jwks_url, 'https://mairie.example/oots/cles?cle=s3cr3t')
      stub_request(:get, 'https://mairie.example/oots/cles?cle=s3cr3t').to_return(status: 404)

      read_state(exchange)

      expect(response).to have_http_status(:bad_gateway)
      expect(response.parsed_body).to include('code' => 'requester_keys_unreachable',
        'error' => "l'adresse des clés que l'inscription déclare, sur mairie.example, a répondu 404")
    end

    # CA10 of OOTS-349: a token narrowed to one exchange reads that one alone.
    it 'reads the exchange a narrowed token names, and no other' do
      other = create(:exchange)
      token = call_token(exchange: exchange.exchange_id)

      read_state(exchange, token:)
      expect(response).to have_http_status(:ok)

      read_state(other, token:)
      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body['code']).to eq('unknown_exchange')
    end

    it 'journals none of its refusals' do
      read_state(exchange, token: nil)
      read_state(create(:exchange, :received))

      expect(AuditEvent.count).to eq(0)
    end
  end

  # RG15 to RG17 of OOTS-345: an integration programs against the code, a
  # person reads the sentence.
  describe 'the code each refusal carries' do
    {
      unknown_requester: ['unknown_requester', :forbidden],
      invalid_token: ['invalid_token', :unauthorized],
      unknown_procedure: ['unknown_procedure', :unprocessable_content],
      unknown_country: ['unknown_country', :unprocessable_content],
      unknown_requirement: ['unknown_requirement', :unprocessable_content],
      common_services_refused: ['common_services_refused', :bad_gateway],
      procedure_not_registered: ['procedure_not_registered', :forbidden],
      exemption_not_declared: ['exemption_not_declared', :unprocessable_content],
    }.each do |key, (code, status)|
      it "answers #{key} as #{code}, #{status}" do
        allow(EvidenceRequest::Fetch).to receive(:call).and_return(failure(key, 'motif'))

        demand(parameters)

        expect(response).to have_http_status(status)
        expect(response.parsed_body).to eq('code' => code, 'error' => 'motif')
      end
    end

    # CA19: upstream, and none of the codes the directories' refusals carry.
    it 'answers a gateway refusal as 502 under a code of its own' do
      allow(EvidenceRequest::Fetch).to receive(:call).and_return(failure(:gateway_refused, 'refusé'))

      demand(parameters)

      expect(response).to have_http_status(:bad_gateway)
      expect(response.parsed_body['code']).to eq('gateway_refused')
    end

    it 'answers a request it cannot honour as bad_request, 422' do
      allow(EvidenceRequest::Fetch).to receive(:call).and_raise(EbmsError, 'motif')

      demand(parameters)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body).to eq('code' => 'bad_request', 'error' => 'motif')
    end

    it 'answers a body that is no JSON under a code of its own, outside the exchange log' do
      lines = turned_away_lines do
        post '/api/v1/evidence_requests', params: '{pas du json', headers: bearer('un-jeton').merge('Content-Type' => 'application/json')
      end

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body['code']).to eq('unreadable_body')
      expect(AuditEvent.count).to eq(0)
      expect(lines.sole).to include('unreadable_body')
    end

    it 'answers a text carrying a null character as an unreadable body, outside the exchange log' do
      lines = turned_away_lines { demand(parameters.merge(procedureCode: "R\u00001")) }

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body['code']).to eq('unreadable_body')
      expect(AuditEvent.count).to eq(0)
      expect(lines.sole).to include('unreadable_body')
    end

    it 'answers a query string carrying a null character as an unreadable body' do
      post '/api/v1/evidence_requests?procedureCode=R%001&countryCode=XX', params: {}, as: :json, headers: bearer('un-jeton')

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body['code']).to eq('unreadable_body')
    end

    it 'answers an exchange identifier carrying a null character as an unreadable request' do
      get '/api/v1/evidence_requests/a%00b'

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body['code']).to eq('unreadable_body')
    end

    it 'gives every reason a status Rack knows' do
      expect(RendersContractRefusals::REFUSALS.values)
        .to all(satisfy { |status| Rack::Utils::SYMBOL_TO_STATUS_CODE.key?(status) })
    end

    # CA17: one reason, one code, which is its key.
    it 'writes each code in snake case' do
      expect(RendersContractRefusals::REFUSALS.keys.map(&:to_s)).to all(match(/\A[a-z]+(_[a-z]+)*\z/))
    end

    # Every failure the chain may end on has its code: a key absent from the
    # table would answer an unhandled 500.
    it 'has a code for every failure the request chain may end on' do
      raised = Rails.root.glob('app/interactors/evidence_request/*.rb')
        .flat_map { |file| File.read(file).scan(/fail_(?:with_error|exchange)\((?:[\w.]+, )?:(\w+)/).flatten }
        .map(&:to_sym).uniq

      expect(RendersContractRefusals::REFUSALS.keys).to include(*raised)
    end
  end

  # RG2 of OOTS-345: the two parameters without which nothing can be asked.
  describe 'the procedure and the country' do
    %i[procedureCode countryCode].each do |name|
      it "refuses a request without #{name}, before calling anything" do
        demand(parameters.except(name))

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body['code']).to eq('parameter_missing')
        expect(response.parsed_body['error']).to include(name.to_s)
        expect(EvidenceRequest::Fetch).not_to have_received(:call)
      end
    end

    # CA26.
    it 'refuses a country code that is no country\'s, and journals it upcased' do
      demand(parameters.merge(countryCode: 'zz'))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('unknown_country')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
      expect(AuditEvent.sole).to have_attributes(event_type: 'request_refused', country_code: 'ZZ')
    end
  end

  # A JSON body may carry numbers and lists where a text is awaited.
  describe 'a value of the wrong JSON type' do
    it 'refuses a country code that is no string, before calling anything' do
      demand(parameters.merge(countryCode: 33))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('parameter_invalid')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
    end

    it 'refuses a flag sent as a list rather than reading it absent' do
      demand(parameters.merge(preview: [false]))

      expect(response.parsed_body['code']).to eq('parameter_invalid')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
    end
  end

  # RG12 and RG13 of OOTS-345: chapter 4.5.1 §2.6 gives `PossibilityForPreview`
  # no default, and the user's right to preview is the default here.
  describe 'the preview' do
    it 'is offered when the caller says nothing of it' do
      demand(parameters)

      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(preview_possible: true))
    end

    it 'is waived when the caller says false' do
      demand(parameters.merge(preview: false))

      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(preview_possible: false))
    end

    # Read as true, `"false"` would take from the caller the exemption it
    # believes it declared; read as false, the user's preview.
    it 'is refused as anything but a JSON boolean' do
      demand(parameters.merge(preview: 'false'))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('parameter_invalid')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
    end
  end

  # RG3 to RG7, RG14, RG17, RG21 of OOTS-345, through the real chain up to the
  # directories: a provider registered in the database, its token sealed with
  # its key.
  describe 'the token of a registered provider' do
    let(:siret) { '00000000000002' }

    before do
      allow(EvidenceRequest::Authenticate).to receive(:call).and_call_original
      stub_token_keys
      RequesterRegistration.register!(siret:, name: 'Mairie de test', jwks_url: 'https://mairie.example/cles',
        delivery_url: 'https://mairie.example/reception', procedures: { '00' => nil, 'T1' => 'Décret de test' })
    end

    # CA21.
    it 'asks on behalf of the registration, checking the signature against its keys' do
      demand(parameters, token: requester_token)

      expect(response).to have_http_status(:accepted)
      expect(requester_key_fetcher).to have_received(:call)
        .with('https://mairie.example/cles', force: anything, public_hosts_only: false)
      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(
        requester: have_attributes(id: siret, delivery_url: 'https://mairie.example/reception'),
        beneficiary: have_attributes(family_name: 'Dupont'),
      ))
    end

    # CA6 and CA7 of OOTS-346: the reference the token gives reaches the
    # exchange the request opens.
    it 'hands the chain the reference the token gives' do
      demand(parameters, token: requester_token(reference: 'dossier-2026/42'))

      expect(response).to have_http_status(:accepted)
      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(reference: 'dossier-2026/42'))
    end

    it 'refuses a reference of 129 characters as invalid_token, opening nothing' do
      demand(parameters, token: requester_token(reference: 'a' * 129))

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body['code']).to eq('invalid_token')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
    end

    # CA3: the token travels in the header, and nowhere else.
    it 'refuses a token passed in the body rather than the header' do
      demand(parameters.merge(beneficiary: requester_token), token: nil)

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body['code']).to eq('invalid_token')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
    end

    # The header is read before anything is decrypted, and what it announces is
    # quoted in the refusal: neither the log nor the answer may choke on it.
    it 'refuses as invalid_token a header announcing a null character' do
      header = JWE::Base64.jwe_encode({ alg: "RSA\u0000", enc: 'A256GCM' }.to_json)
      lines = turned_away_lines { demand(parameters, token: "#{header}.a.b.c.d") }

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body['code']).to eq('invalid_token')
      expect(lines.sole).not_to include("\u0000")
    end

    # CA7 of OOTS-388: whatever the header announces, the log keeps one line.
    it 'writes a header announcing a line break on a single line of the log' do
      header = JWE::Base64.jwe_encode({ alg: "RSA\nfaux", enc: 'A256GCM' }.to_json)
      lines = turned_away_lines { demand(parameters, token: "#{header}.a.b.c.d") }

      expect(response.parsed_body['code']).to eq('invalid_token')
      expect(lines.sole).not_to include("\n")
      expect(lines.sole).to be_valid_encoding
    end

    # CA2 of OOTS-388: the issuer, the signature and the keys are read before
    # the token is spent, and their refusals name nobody.
    {
      'from a SIRET nobody registered' => ['unknown_requester', lambda {
        demand(parameters, token: requester_token(iss: '00000000000009'))
      }],
      'signed with a key the registration does not publish' => ['invalid_token', lambda {
        demand(parameters, token: requester_token(signing_key: OpenSSL::PKey::EC.generate('prime256v1')))
      }],
      'whose keys cannot be read' => ['requester_keys_unreachable', lambda {
        allow(requester_key_fetcher).to receive(:call).and_raise(Faraday::ConnectionFailed, 'connexion refusée')
        demand(parameters, token: requester_token)
      }],
    }.each do |what, (code, call)|
      it "writes the refusal of a token #{what} to the application log, not to the exchange log" do
        lines = turned_away_lines do
          expect { instance_exec(&call) }.not_to change(AuditEvent, :count)
        end

        expect(response.parsed_body['code']).to eq(code)
        expect(lines.sole).to include(code)
      end
    end

    # CA3 of OOTS-388.
    it 'writes the refusal of a token presented a second time to the application log alone' do
      token = requester_token
      demand(parameters, token:)

      lines = turned_away_lines do
        expect { demand(parameters, token:) }.not_to change(AuditEvent, :count)
      end

      expect(lines.sole).to include('invalid_token')
    end

    # CA8 of OOTS-388: once the token is spent, the caller is known, and its
    # refusals go to the exchange log under its name.
    it 'journals the refusal of a request it has authenticated, under the requester' do
      lines = turned_away_lines { demand(parameters.except(:countryCode), token: requester_token) }

      expect(response.parsed_body['code']).to eq('parameter_missing')
      expect(AuditEvent.sole).to have_attributes(event_type: 'request_refused', evidence_requester_id: siret)
      expect(lines).to be_empty
    end

    it 'challenges a caller that presents no token for a Bearer one' do
      demand(parameters, token: nil)

      expect(response.headers['WWW-Authenticate']).to eq('Bearer')
    end

    it 'challenges a caller whose token it refuses, naming why' do
      demand(parameters, token: 'pas-un-jeton')

      expect(response.headers['WWW-Authenticate']).to eq('Bearer error="invalid_token"')
    end

    {
      'signed with a key the registration does not publish' => -> { { signing_key: OpenSSL::PKey::EC.generate('prime256v1') } },
      'addressed to another deployment' => -> { { aud: 'https://autre.example' } },
      'expiring in ten minutes' => -> { { exp: 10.minutes.from_now.to_i } },
      'expired' => -> { { exp: 1.minute.ago.to_i } },
      'without exp' => -> { { exp: nil } },
      'without jti' => -> { { jti: nil } },
      'without aud' => -> { { aud: nil } },
    }.each do |what, claims|
      it "refuses a token #{what} as invalid_token" do
        demand(parameters, token: requester_token(**instance_exec(&claims)))

        expect(response).to have_http_status(:unauthorized)
        expect(response.parsed_body['code']).to eq('invalid_token')
        expect(EvidenceRequest::Fetch).not_to have_received(:call)
      end
    end

    # CA7.
    it 'refuses a token presented a second time' do
      token = requester_token

      demand(parameters, token:)
      demand(parameters, token:)

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body['code']).to eq('invalid_token')
      expect(EvidenceRequest::Fetch).to have_received(:call).once
    end

    # RG7: a token serves once, whatever the call it carried became.
    it 'refuses a token a refused request has already spent' do
      token = requester_token

      demand(parameters.except(:countryCode), token:)
      demand(parameters, token:)

      expect(response.parsed_body['code']).to eq('invalid_token')
      expect(EvidenceRequest::Fetch).not_to have_received(:call)
    end

    # CA14, from the registration in the database to the flag handed on.
    it 'waives the preview under a procedure whose registration declares the exemption' do
      demand(parameters.merge(procedureCode: 'T1', preview: false), token: requester_token)

      expect(response).to have_http_status(:accepted)
      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(preview_possible: false))
    end

    it 'answers 502 under its own code when the address of the keys does not answer' do
      allow(JwksFetcher).to receive(:new).and_call_original
      stub_request(:get, 'https://mairie.example/cles').to_timeout

      demand(parameters, token: requester_token)

      expect(response).to have_http_status(:bad_gateway)
      expect(response.parsed_body['code']).to eq('requester_keys_unreachable')
    end

    # OOTS-404: only the body of a `2XX` is a key set, and what is not one is
    # never held — read here through a cache that holds, as production's does.
    context 'when the address of the keys answers something that is not a key set' do
      let(:keys) { 'https://mairie.example/cles' }
      let(:key_set) { { keys: [JWT::JWK.new(requester_signing_key).export] }.to_json }

      before do
        allow(JwksFetcher).to receive(:new).and_call_original
        allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      end

      # CA8.
      it 'answers 502 under its own code on a redirection, opening nothing' do
        stub_request(:get, keys).to_return(status: 302, headers: { 'Location' => 'https://ailleurs.example/cles' })

        demand(parameters, token: requester_token)

        expect(response).to have_http_status(:bad_gateway)
        expect(response.parsed_body['code']).to eq('requester_keys_unreachable')
        expect(EvidenceRequest::Fetch).not_to have_received(:call)
        expect(a_request(:any, /ailleurs\.example/)).not_to have_been_made
      end

      # CA10, CA11.
      it 'reads no key set off a redirection, and checks the next token against the set answered 200' do
        stub_request(:get, keys).to_return({ status: 302, body: key_set }, { status: 200, body: key_set })

        demand(parameters, token: requester_token)
        expect(response).to have_http_status(:bad_gateway)
        expect(response.parsed_body['code']).to eq('requester_keys_unreachable')

        demand(parameters, token: requester_token)
        expect(response).to have_http_status(:accepted)
      end

      # CA13, CA14.
      it 'answers 502 under its own code on a body that is not JSON, and checks the next token against the set answered 200' do
        stub_request(:get, keys).to_return({ status: 200, body: '<html>Maintenance</html>' }, { status: 200, body: key_set })

        demand(parameters, token: requester_token)
        expect(response).to have_http_status(:bad_gateway)
        expect(response.parsed_body).to include('code' => 'requester_keys_unreachable',
          'error' => a_string_including("n'est pas un document JSON"))

        demand(parameters, token: requester_token)
        expect(response).to have_http_status(:accepted)
      end

      # OOTS-466 CA5: the bound exceeded is said, the path of the address is not.
      it 'answers 502 under its own code on a key set larger than the ceiling' do
        stub_request(:get, keys).to_return(status: 200, body: 'a' * (JwksFetcher::MAX_KEY_SET_SIZE + 1))

        demand(parameters, token: requester_token)

        expect(response).to have_http_status(:bad_gateway)
        expect(response.parsed_body).to include('code' => 'requester_keys_unreachable',
          'error' => 'le jeu de clés dépasse 1000000 octets, la lecture est interrompue')
      end

      it 'answers 502 under its own code on a reading that lasts more than the timeout' do
        stub_request(:get, keys).to_return(status: 200, body: key_set)
        allow(JwksFetcher).to receive(:new).and_wrap_original do |original|
          original.call.tap { |fetcher| allow(fetcher).to receive(:monotonic).and_return(0.0, 5.0, 11.0) }
        end

        demand(parameters, token: requester_token)

        expect(response).to have_http_status(:bad_gateway)
        expect(response.parsed_body).to include('code' => 'requester_keys_unreachable',
          'error' => 'la lecture du jeu de clés dépasse 10 s, elle est interrompue')
      end

      # CA15: the token's own JSON is still the token's fault.
      it 'refuses a token whose payload is not JSON as invalid_token' do
        stub_request(:get, keys).to_return(status: 200, body: key_set)
        header = Base64.urlsafe_encode64({ alg: 'ES256', kid: JWT::JWK.new(requester_signing_key).kid }.to_json, padding: false)
        signed = [header, Base64.urlsafe_encode64('pas du json', padding: false), 'signature'].join('.')
        token = JWE.encrypt(signed, our_decryption_key.public_key, alg: 'RSA-OAEP-256', enc: 'A256GCM')

        demand(parameters, token:)

        expect(response).to have_http_status(:unauthorized)
        expect(response.parsed_body['code']).to eq('invalid_token')
      end
    end

    # OOTS-401: a registration recorded before its host was checked, or whose
    # name has turned internal since, is refused at the call.
    context 'when this deployment runs over TLS' do
      before do
        allow(Settings).to receive(:oots_france_url).and_return('https://oots.example.fr')
        allow(JwksFetcher).to receive(:new).and_call_original
      end

      # CA5: `2130706433` is `127.0.0.1` written otherwise, resolved as the
      # connection would, without a resolution held.
      it 'answers 502 under its own code when the host of the keys is internal, written as a number' do
        RequesterRegistration.find_by!(siret:).update_column(:jwks_url, 'https://2130706433/cles')

        demand(parameters, token: requester_token)

        expect(response).to have_http_status(:bad_gateway)
        expect(response.parsed_body['code']).to eq('requester_keys_unreachable')
        expect(a_request(:any, /2130706433|127\.0\.0\.1/)).not_to have_been_made
      end

      # CA8: public when it was registered, the name now resolves to the loopback.
      it 'answers 502 under its own code, saying the host is internal, when the name of the keys has turned internal' do
        allow(PublicHost).to receive(:addresses).with('mairie.example').and_return(['127.0.0.1'])

        demand(parameters, token: requester_token)

        expect(response).to have_http_status(:bad_gateway)
        expect(response.parsed_body).to include('code' => 'requester_keys_unreachable',
          'error' => a_string_including("l'adresse des clés que l'inscription déclare désigne un hôte interne"))
        expect(a_request(:get, 'https://mairie.example/cles')).not_to have_been_made
      end
    end

    it 'answers 502 under its own code when the keys of the requester cannot be read' do
      allow(requester_key_fetcher).to receive(:call).and_raise(Faraday::ConnectionFailed, 'connexion refusée')

      demand(parameters, token: requester_token)

      expect(response).to have_http_status(:bad_gateway)
      expect(response.parsed_body['code']).to eq('requester_keys_unreachable')
    end

    # OOTS-403: what a provider puts in the path or the query of its address is
    # its own, and may be a secret; the refusal comes before any signature is
    # checked, so it names the host alone.
    context 'when the address of the keys carries a secret' do
      let(:keys) { 'https://mairie.example/oots/cles?cle=s3cr3t' }

      before do
        allow(JwksFetcher).to receive(:new).and_call_original
        RequesterRegistration.find_by!(siret:).update_column(:jwks_url, keys)
      end

      # CA3, CA5.
      it 'says the host and the status it answered, never the address' do
        stub_request(:get, keys).to_return(status: 404)

        demand(parameters, token: requester_token)

        expect(response).to have_http_status(:bad_gateway)
        expect(response.parsed_body).to include('code' => 'requester_keys_unreachable',
          'error' => "l'adresse des clés que l'inscription déclare, sur mairie.example, a répondu 404")
      end

      # CA5.
      it 'says in French that the host did not answer, never the address' do
        stub_request(:get, keys).to_timeout

        demand(parameters, token: requester_token)

        expect(response.parsed_body['error'])
          .to start_with("l'adresse des clés que l'inscription déclare, sur mairie.example, n'a pas répondu : ")
          .and(satisfy { |error| error.exclude?('/oots/cles') && error.exclude?('s3cr3t') })
      end

      # CA6.
      it 'logs the refusal without the path or the query of the address' do
        stub_request(:get, keys).to_return(status: 500)
        lines = []
        allow(Rails.logger).to receive(:info).and_wrap_original { |_info, line = nil, &| lines << line if line.is_a?(String) }

        demand(parameters, token: requester_token)

        refusal = lines.grep(/requester_keys_unreachable/).sole
        expect(refusal).to include('mairie.example', '500')
        expect(refusal).not_to include('/oots/cles', 's3cr3t')
      end
    end

    # CA18.
    it 'refuses a SIRET nobody registered as unknown_requester' do
      demand(parameters, token: requester_token(iss: '00000000000009'))

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body['code']).to eq('unknown_requester')
    end
  end

  # OOTS-500: the test requester no registration holds, its token signed with
  # the published key.
  describe 'the token of the test requester' do
    before do
      allow(EvidenceRequest::Authenticate).to receive(:call).and_call_original
      stub_token_keys
    end

    # CA1.
    it 'asks under 00, reading its keys at no address' do
      demand(parameters, token: requester_token(**test_requester_signing))

      expect(response).to have_http_status(:accepted)
      expect(requester_key_fetcher).not_to have_received(:call)
      expect(a_request(:any, /./)).not_to have_been_made
      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(
        requester: have_attributes(id: TestRequester::ID, delivery_url: nil), preview_possible: true,
      ))
    end

    it 'refuses a token another key signed under its identifier' do
      demand(parameters, token: requester_token(**test_requester_signing, signing_key: requester_signing_key))

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body['code']).to eq('invalid_token')
    end

    # CA4 and CA11, through the real check of the registration.
    context 'when the chain checks what it may ask' do
      before do
        allow(EvidenceRequest::Fetch).to receive(:call).and_call_original
        allow(DomibusClient).to receive(:new).and_return(instance_double(DomibusClient))
        allow(Directories::CommonServices).to receive(:new).and_raise('no directory is to be asked')
      end

      it 'refuses another procedure as procedure_not_registered' do
        demand(parameters.merge(procedureCode: 'T1'), token: requester_token(**test_requester_signing))

        expect(response).to have_http_status(:forbidden)
        expect(response.parsed_body['code']).to eq('procedure_not_registered')
      end

      it 'refuses to waive the preview as exemption_not_declared' do
        demand(parameters.merge(preview: false), token: requester_token(**test_requester_signing))

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body['code']).to eq('exemption_not_declared')
      end
    end

    # CA6.
    {
      'joins the directories of production' => { 'COMMON_SERVICES_ENVIRONMENT' => 'prod' },
      'joins an API Particulier other than its staging' => { 'API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr' },
    }.each do |what, environment|
      it "refuses it as unknown_requester where the deployment #{what}" do
        with_environment(environment) { demand(parameters, token: requester_token(**test_requester_signing)) }

        expect(response).to have_http_status(:forbidden)
        expect(response.parsed_body['code']).to eq('unknown_requester')
      end
    end
  end

  # CA15, CA13 and CA14, through the real check of the registration.
  describe 'what the registration allows' do
    let(:requester) { build(:evidence_requester, procedure_codes: %w[T1], preview_exemptions: []) }
    let(:gateway) { instance_double(DomibusClient) }

    before do
      allow(EvidenceRequest::Fetch).to receive(:call).and_call_original
      allow(DomibusClient).to receive(:new).and_return(gateway)
      allow(Directories::CommonServices).to receive(:new).and_raise('no directory is to be asked')
    end

    it 'refuses a procedure the registration does not carry, and sends nothing' do
      demand(parameters.merge(procedureCode: 'R1'))

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body['code']).to eq('procedure_not_registered')
    end

    # OOTS-408 CA18: the example procedure registers `AM1` alone.
    context 'with the registration `rails demo:register` writes for the example procedure' do
      let(:requester) do
        Demo::Registrations.register!(**PublicAddress.demo_registration(Demo::Registrations.address))
        Directories::EvidenceRequesters.new.find(Demo::Entrance::EXAMPLE.requester_id)
      end

      it 'refuses the procedure of the demonstration it does not play' do
        demand(parameters.merge(procedureCode: 'T1'))

        expect(response).to have_http_status(:forbidden)
        expect(response.parsed_body['code']).to eq('procedure_not_registered')
      end
    end

    it 'refuses to waive the preview under a procedure that declares no exemption, and sends nothing' do
      demand(parameters.merge(procedureCode: 'T1', preview: false))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['code']).to eq('exemption_not_declared')
    end
  end

  # RG10 of OOTS-345.
  describe 'the routes it replaces' do
    it 'answers none of them' do
      get '/requete/pieceJustificative', params: parameters
      expect(response).to have_http_status(:not_found)

      get "/requete/#{exchange.exchange_id}"
      expect(response).to have_http_status(:not_found)

      post "/requete/#{exchange.exchange_id}/previsualisation"
      expect(response).to have_http_status(:not_found)
    end
  end

  def read_state(exchange, token: call_token)
    exchange_id = exchange.is_a?(Exchange) ? exchange.exchange_id : exchange
    get "/api/v1/evidence_requests/#{exchange_id}", headers: token ? bearer(token) : {}
  end

  def demand(body, token: 'un-jeton')
    post '/api/v1/evidence_requests', params: body, as: :json, headers: token ? bearer(token) : {}
  end

  # A real context rather than a double: `Interactor::Context` answers through
  # `method_missing`, so a verifying double cannot know what it implements and
  # refuses every message.
  def failure(key, message)
    Interactor::Context.build.tap do |context|
      context.fail!(error: { key:, errors: [message] })
    rescue Interactor::Failure
      nil
    end
  end
end
