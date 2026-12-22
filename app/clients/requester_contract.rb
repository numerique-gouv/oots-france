# The requester contract called inside the process that serves the request
# card or the demonstration's token route, rather than over HTTP on the
# deployment itself: a request waiting on a second thread of the same server
# deadlocks once every thread waits alike (OOTS-426).
#
# Through the router, so that each call reaches the controller the published
# route reaches, under every one of its callbacks: the token, the switch, the
# refusals and what the exchange log records are written once, there. Below the
# middleware stack, which has already run for the request that calls: its
# session, cookies and host checks have nothing to say of a call that never
# left the process.
class RequesterContract
  RESOLUTION_PATH = '/api/v1/resolution'.freeze
  EVIDENCE_REQUESTS_PATH = '/api/v1/evidence_requests'.freeze

  # A Rack key no HTTP request can carry, Rack prefixing every header with
  # `HTTP_`: what tells `ResolutionsController` the call is the card's, which
  # counts each browser itself.
  IN_PROCESS = 'oots_france.in_process'.freeze

  # The evidence OOTS-France holds for an exchange, as the contract served it:
  # the bytes as they arrived, under the type they arrived as.
  Evidence = Data.define(:status, :content_type, :bytes) do
    def readable? = status == Demo::ContractAnswer::READABLE

    def media_type = content_type.to_s.split(';').first.to_s.strip.downcase.presence
  end

  # Where the calls go, when not the application's router: a suite answering them.
  class_attribute :target, instance_accessor: false

  # `answers` by evidence type identifier, then by question identifier: the
  # shape `providerClassification` takes on this route.
  def resolve(procedure_code:, country_code:, requirement_id: nil, answers: {}, specification: nil,
              outside_procedure: false)
    call(:get, RESOLUTION_PATH, query: {
      procedureCode: procedure_code, countryCode: country_code, requirementId: requirement_id,
      providerClassification: answers.presence, specification: specification&.identifier,
      requirementOutsideProcedure: (true if outside_procedure)
    }.compact)
  end

  # `preview` is never sent: absent, the preview is offered, and only
  # « applicable Union or national law » exempts a procedure from it — the SDG
  # regulation, article 14(5).
  def request_evidence(procedure_code:, country_code:, token:, requirement_id: nil, evidence_type_id: nil,
                       specification: nil, outside_procedure: false, provider_classifications: {})
    call(:post, EVIDENCE_REQUESTS_PATH, token:, body: {
      procedureCode: procedure_code, countryCode: country_code, requirementId: requirement_id,
      evidenceTypeId: evidence_type_id, specification: specification&.identifier, requirementOutsideProcedure: (true if outside_procedure),
      providerClassification: provider_classifications.presence
    }.compact)
  end

  def read_state(exchange_id, token:) = call(:get, exchange_path(exchange_id), token:)

  def retrieve_evidence(exchange_id, token:)
    path = "#{exchange_path(exchange_id)}/document"
    status, headers, body = dispatch(:get, path, token:)

    Evidence.new(status:, content_type: headers.to_h.transform_keys(&:downcase)['content-type'], bytes: body)
  end

  def confirm_preview(exchange_id:, token:, resume_location:, provider_classifications: {})
    call(:post, "#{exchange_path(exchange_id)}/preview", token:,
      body: { returnUrl: resume_location, providerClassification: provider_classifications.presence }.compact)
  end

  private

  def router = self.class.target || Rails.application.routes

  def exchange_path(exchange_id) = "#{EVIDENCE_REQUESTS_PATH}/#{CGI.escape(exchange_id.to_s)}"

  def call(verb, path, token: nil, query: nil, body: nil)
    status, _headers, answer = dispatch(verb, path, token:, query:, body:)

    Demo::ContractAnswer.from(status:, body: answer.force_encoding(Encoding::UTF_8), path:)
  end

  # Under the default locale: what the contract refuses and journals reaches a
  # machine, never the reader the card speaks to. The body is read as bytes, a
  # document being no text.
  def dispatch(verb, path, token: nil, query: nil, body: nil)
    env = environment(verb, path, token:, query:, body:)
    status, headers, chunks = I18n.with_locale(I18n.default_locale) { router.call(env) }

    [status, headers, read(chunks)]
  # A failure of the database is let through: on the connection of the caller,
  # perhaps inside its transaction, it would otherwise leave that transaction
  # aborted while the caller carries on as if the contract were unreachable.
  rescue ActiveRecord::ActiveRecordError
    raise
  rescue StandardError => e
    raise unreachable(path, e)
  end

  def unreachable(path, error)
    failure = LogLine.t('clients.requester_contract.failed', path:, error: "#{error.class}: #{error.message}")
    Rails.logger.error([failure, *error.backtrace&.first(10)].join("\n"))
    DemoContractError.new(failure)
  end

  def environment(verb, path, token:, query:, body:)
    address = "#{Settings.oots_france_url}#{path}"
    address += "?#{query.to_query}" if query.present?
    headers = { 'CONTENT_TYPE' => ('application/json' if body), 'HTTP_AUTHORIZATION' => ("Bearer #{token}" if token) }

    Rack::MockRequest.env_for(address, method: verb.to_s.upcase, input: body&.to_json)
      .merge(Rails.application.env_config, headers.compact, IN_PROCESS => true)
  end

  def read(chunks)
    bytes = ''.b
    chunks.each { |chunk| bytes << chunk.b }
    bytes
  ensure
    chunks.close if chunks.respond_to?(:close)
  end
end
