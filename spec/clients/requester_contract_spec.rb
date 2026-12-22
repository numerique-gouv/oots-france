require 'rails_helper'

# The contract called inside the process answers what the route answers over
# HTTP, through the same controller (OOTS-426 RG4, RG5, CA7): each example
# makes the same call both ways and compares the status, the code and the
# fields.
RSpec.describe RequesterContract, type: :request do
  subject(:contract) { described_class.new }

  let(:exchange) { create(:exchange) }

  before do
    register_reader
    allow(Settings).to receive(:evidence_request_enabled?).and_return(true)
  end

  def answered_as_over_http(answer)
    expect([answer.status, answer.payload]).to eq([response.status, response.parsed_body])
  end

  def demand_over_http(body, token)
    post api_evidence_requests_path, params: body.to_json,
      headers: bearer(token).merge('Content-Type' => 'application/json')
  end

  describe 'the state of an exchange' do
    def both_ways(token)
      get api_evidence_request_path(exchange.exchange_id), headers: bearer(token)
      contract.read_state(exchange.exchange_id, token:)
    end

    it 'answers the state the route answers' do
      answer = both_ways(call_token(exchange: exchange.exchange_id))

      answered_as_over_http(answer)
      expect(answer).to be_readable
    end

    it 'refuses a token its requester did not sign, as the route does (CA3)' do
      answer = both_ways(call_token(signing_key: OpenSSL::PKey::EC.generate('prime256v1')))

      answered_as_over_http(answer)
      expect(answer.error).to be_present
      expect(answer.payload['code']).to eq('invalid_token')
    end

    it 'refuses the exchange of another requester, as the route does (CA5)' do
      RequesterRegistration.register!(siret: '00000000000003', name: 'Autre', jwks_url: 'https://autre.example/cles',
        delivery_url: 'https://autre.example/reception', procedures: { '00' => nil })

      answered_as_over_http(both_ways(call_token(iss: '00000000000003')))
      expect(response.parsed_body['code']).to eq('unknown_exchange')
    end

    it 'leaves nothing in the exchange log when it refuses (CA8)' do
      expect { both_ways(call_token(signing_key: OpenSSL::PKey::EC.generate('prime256v1'))) }
        .not_to change(AuditEvent, :count)
    end

    it 'answers in the default locale whatever the reader chose' do
      english, french = %i[en fr].map do |locale|
        I18n.with_locale(locale) { contract.read_state(exchange.exchange_id, token: 'illisible') }
      end

      expect(english.error).to eq(french.error)
    end
  end

  describe 'the evidence of an exchange' do
    let(:exchange) { create(:exchange, :sent) }
    let(:content) { "%PDF-1.7\xFF\x00\xC3".b }

    before { exchange.hold_evidence!(MimePart.new(mime_type: 'application/pdf', content_id: 'cid:piece@oots', content:)) }

    it 'hands over the bytes and their type the route hands over' do
      token = call_token(exchange: exchange.exchange_id)
      get "/api/v1/evidence_requests/#{exchange.exchange_id}/document", headers: bearer(token)
      evidence = contract.retrieve_evidence(exchange.exchange_id, token: call_token(exchange: exchange.exchange_id))

      expect(evidence).to be_readable
      expect([evidence.status, evidence.content_type, evidence.bytes])
        .to eq([response.status, response.headers['Content-Type'], response.body.b])
      expect(evidence.bytes).to eq(content)
    end
  end

  describe 'a request' do
    let(:body) { { procedureCode: 'T9', countryCode: 'FR' } }

    def both_ways(**)
      demand_over_http(body, requester_token(**))
      contract.request_evidence(procedure_code: 'T9', country_code: 'FR', token: requester_token(**))
    end

    # Two tokens of the same content, the first spent over HTTP.
    it 'refuses a procedure the registration does not declare, as the route does' do
      answered_as_over_http(both_ways)
      expect(response.parsed_body['code']).to eq('procedure_not_registered')
    end

    it 'journals that refusal, the token having been opened and spent (CA8)' do
      demanded = -> { contract.request_evidence(procedure_code: 'T9', country_code: 'FR', token: requester_token) }

      expect(&demanded).to change(AuditEvent, :count).by(1)
    end

    it 'refuses a token already presented (CA4)' do
      allow(EvidenceRequest::Fetch).to receive(:call).and_return(Interactor::Context.build(exchange:))
      token = requester_token
      contract.request_evidence(procedure_code: '00', country_code: 'FR', token:)

      answer = contract.request_evidence(procedure_code: '00', country_code: 'FR', token:)

      expect([answer.status, answer.payload['code']]).to eq([401, 'invalid_token'])
    end

    it 'passes on what the card named, as the route reads it' do
      allow(EvidenceRequest::Fetch).to receive(:call).and_return(Interactor::Context.build(exchange:))
      requirement = 'https://sr.acc.oots.tech.ec.europa.eu/requirements/2d21a531-d30e-4e30-9e5e-b53d6aedb30b'
      evidence_type = 'https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/AT/198ab7cc-0000'
      answers = { '1254f10f-406e-4f28-b1ba-d107b93fa264' => 'TC03' }

      answer = contract.request_evidence(procedure_code: '00', country_code: 'FR', token: requester_token,
        requirement_id: requirement, evidence_type_id: evidence_type, provider_classifications: answers)

      expect(answer).to be_accepted
      expect(EvidenceRequest::Fetch).to have_received(:call).with(hash_including(
        requirement_id: requirement, evidence_type_id: evidence_type, provider_classification_answers: answers,
      ))
    end

    it 'raises what the contract raised as an outage, rather than a refusal (CA10)' do
      allow(EvidenceRequest::Fetch).to receive(:call).and_raise(RuntimeError, 'panne')

      expect { contract.request_evidence(procedure_code: '00', country_code: 'FR', token: requester_token) }
        .to raise_error(DemoContractError, /panne/)
    end

    it 'lets a failure of the database through, which its caller must see' do
      allow(EvidenceRequest::Fetch).to receive(:call).and_raise(ActiveRecord::StatementInvalid, 'panne')

      expect { contract.request_evidence(procedure_code: '00', country_code: 'FR', token: requester_token) }
        .to raise_error(ActiveRecord::StatementInvalid)
    end
  end

  describe 'the switch of the service' do
    before { allow(Settings).to receive(:evidence_request_enabled?).and_return(false) }

    it 'closes every call, as it closes every route (CA6)' do
      answers = [
        contract.resolve(procedure_code: '00', country_code: 'FR'),
        contract.request_evidence(procedure_code: '00', country_code: 'FR', token: requester_token),
        contract.read_state(exchange.exchange_id, token: call_token),
      ]

      expect(answers.map { |answer| [answer.status, answer.payload['code']] }).to all(eq([501, 'service_closed']))
    end
  end

  describe 'the confirmation of a preview' do
    let(:awaiting) { create(:exchange, :preview_required, :with_request_basis) }
    let(:confirmed) do
      reopened = build(:exchange, :preview_confirmed, exchange_id: awaiting.exchange_id,
        conversation_id: awaiting.conversation_id)
      Interactor::Context.build(exchange: reopened, preview_link: PreviewLink.new(
        location: awaiting.preview_location, return_location: 'https://oots.example.fr/retour/x',
        specification: awaiting.specification,
      ))
    end
    let(:answers) { { '1254f10f-406e-4f28-b1ba-d107b93fa264' => 'TC03' } }

    before do
      allow(EvidenceRequest::Authenticate).to receive(:call).and_return(Interactor::Context.build(
        requester: build(:evidence_requester, id: awaiting.evidence_requester_id), beneficiary: build(:natural_person),
      ))
      allow(EvidenceRequest::ConfirmPreview).to receive(:call).and_return(confirmed)
    end

    it 'answers what the route answers, the return address and the answers passed on' do
      post api_preview_confirmation_path(awaiting.exchange_id), as: :json, headers: bearer('jeton'),
        params: { returnUrl: 'https://demarche.example.fr/reprise', providerClassification: answers }

      answered_as_over_http(contract.confirm_preview(exchange_id: awaiting.exchange_id, token: 'jeton',
        resume_location: 'https://demarche.example.fr/reprise', provider_classifications: answers))
      expect(EvidenceRequest::ConfirmPreview).to have_received(:call).with(hash_including(
        resume_location: 'https://demarche.example.fr/reprise', provider_classification_answers: answers,
      )).twice
    end
  end

  describe 'a resolution' do
    it 'passes on the requirement, the answers, the version and the line outside the procedure' do
      refused = Interactor::Context.build
      expect { refused.fail!(error: { key: :parameter_missing, errors: ['x'] }) }.to raise_error(Interactor::Failure)
      allow(PortalResolution::Resolve).to receive(:call).and_return(refused)
      requirement = 'https://sr.acc.oots.tech.ec.europa.eu/requirements/2d21a531-d30e-4e30-9e5e-b53d6aedb30b'
      answers = { 'https://sr.example/types/1' => { '1254f10f-406e-4f28-b1ba-d107b93fa264' => 'TC03' } }

      contract.resolve(procedure_code: '00', country_code: 'DE', requirement_id: requirement, answers:,
        specification: EdmSpecification::V1_2, outside_procedure: true)

      expect(PortalResolution::Resolve).to have_received(:call).with(
        procedure_code: '00', country_code: 'DE', requirement_id: requirement, provider_classification_answers: answers,
        requested_specification: EdmSpecification::V1_2, outside_procedure: true,
      )
    end

    it 'refuses a country it does not know, as the route does' do
      get api_resolution_path, params: { procedureCode: '00', countryCode: 'ZZ' }

      answered_as_over_http(contract.resolve(procedure_code: '00', country_code: 'ZZ'))
      expect(response.parsed_body['code']).to eq('unknown_country')
    end

    it 'refuses a procedure code outside the procedure R-EDM-REQ-C003 does not admit, as the route does' do
      requirement = 'https://sr.acc.oots.tech.ec.europa.eu/requirements/2d21a531-d30e-4e30-9e5e-b53d6aedb30b'
      get api_resolution_path, params: { procedureCode: 'ZZ9', countryCode: 'DE', requirementId: requirement,
                                         requirementOutsideProcedure: 'true' }

      answered_as_over_http(contract.resolve(procedure_code: 'ZZ9', country_code: 'DE', requirement_id: requirement,
        outside_procedure: true))
      expect(response.parsed_body['code']).to eq('unknown_procedure')
    end
  end
end
