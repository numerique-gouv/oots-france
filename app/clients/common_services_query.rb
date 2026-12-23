# The query transaction of chapter 3.6.2. The acceptance instance sends no
# `Cache-Control`, `ETag` or `Expires`: freshness cannot be derived from the
# answer, so it is chosen here.
class CommonServicesQuery
  SEARCH_PATH = 'rest/search'.freeze

  # Chapter 3.4 §4 asks clients to limit unnecessary access and recommends a
  # proxy cache, without fixing a delay or a freshness.
  TIMEOUT = 10
  CACHE_DURATION = 1.hour

  # `fresh` never reads the cache: what a submission would replace must be read
  # as it is now, an answer an hour old making a difference that would have
  # France submit blind (chapter 3.6.3 §3.1).
  #
  # Without `instance`, each query goes to the instance its `country-code`
  # designates (chapter 3.4 §3).
  #
  # `recorder` is told every body before it is parsed: a refusal is an answer a
  # copy of the directories replays.
  def initialize(service, instance: nil, environment: nil, signature: nil, connection: nil, fresh: false, recorder: nil)
    @service = service
    @instance = instance
    @environment = environment
    @recorder = recorder
    @signature = signature
    @signatures = {}
    @connection = connection
    @fresh = fresh
    @asked = {}
  end

  # Chapter 3.6.2 §2.6 has an instance supporting none of the versions asked
  # for refuse by an invalid-request exception, and says nothing of what the
  # client does next. Italy refuses `oots-cs:v2.0` that way on acceptance, by
  # these codes, so a query refused by one of them under that version is asked
  # once more under `FALLBACK` — never on a refusal whose signature did not
  # check out, which raises without a code.
  VERSION_REFUSED = %w[EB:ERR:0003 DSD:ERR:0003].freeze

  def search(parameters, parser:)
    instance = instance_for(parameters)
    specification = retained(instance) || CommonServicesSpecification::IDENTIFIER

    ask(parameters, parser:, instance:, specification:)
  rescue CommonServicesError => e
    raise unless specification == CommonServicesSpecification::IDENTIFIER && e.code.in?(VERSION_REFUSED)

    fall_back(parameters, parser:, instance:)
  end

  # Chapter 3.6.2 §2.5 has the body read whatever the status: an instance may
  # refuse with a 400 carrying a signed RegRep refusal, which is then verified
  # and read like any other answer.
  def read(parameters, instance: instance_for(parameters), specification: CommonServicesSpecification::IDENTIFIER)
    body, headers = get(url(instance), parameters, specification)

    verify!(body, headers, instance)
    body
  end

  def answered_under(parameters) = @asked.fetch(instance_key(parameters), CommonServicesSpecification::IDENTIFIER)

  private

  def get(endpoint, parameters, specification)
    response = connection.get(endpoint, parameters, 'Accept-Version' => specification)
    [response.body, response.headers]
  rescue Faraday::Error => e
    raise unreachable(endpoint, e) unless CommonServicesResponseParser.refusal?(e.response&.dig(:body))

    [e.response[:body], e.response[:headers] || {}]
  end

  # Read and write rather than `fetch`, so that the parser decides what is
  # written: a refusal arrives with the same 200 and the same valid signature as
  # an answer, and cached it would keep serving a directory's passing failure
  # for the whole freshness window.
  def ask(parameters, parser:, instance:, specification:)
    endpoint = url(instance)
    key = cache_key(endpoint, parameters, parser, specification)
    @asked[instance_key(parameters)] = specification
    cached = Rails.cache.read(key) unless @fresh
    return cached if cached.instance_of?(parser)

    body = read(parameters, instance:, specification:)
    @recorder&.call(parameters, body, specification)
    parsed = parser.new(body, specification:)
    remember(endpoint, key, parsed)

    parsed
  end

  def fall_back(parameters, parser:, instance:)
    ask(parameters, parser:, instance:, specification: CommonServicesSpecification::FALLBACK).tap { retain(instance) }
  rescue CommonServicesError => e
    retain(instance) if e.code.present? && !e.code.in?(VERSION_REFUSED)
    raise
  end

  def retained(instance) = Rails.cache.read(retention_key(instance))

  def retain(instance)
    Rails.cache.write(retention_key(instance), CommonServicesSpecification::FALLBACK,
      expires_in: CACHE_DURATION)
  rescue StandardError => e
    Rails.logger.warn(LogLine.t('clients.common_services_query.fallback_not_retained', url: url(instance), error: e.message))
  end

  def retention_key(instance) = "common_services/specification/#{url(instance)}"

  # Without resolving the instance: a page asks after a query whose instance the
  # DNS may never have named.
  def instance_key(parameters) = @instance ? :configured : (country_code(parameters).presence || Declaration::COUNTRY).upcase

  def instance_for(parameters)
    @instance || CommonServicesInstance.new(@service, environment: @environment, country: country_code(parameters))
  end

  def country_code(parameters) = parameters.stringify_keys['country-code']

  def url(instance) = "#{instance.base_url.chomp('/')}/#{SEARCH_PATH}"

  def verify!(body, headers, instance)
    signature_for(instance).verify!(body:, digest: headers['digest'], signature: headers['oots-response-sig'])
  end

  def signature_for(instance)
    return @signature if @signature

    @signatures[[instance.certificates, instance.signer_unit]] ||=
      CommonServicesSignature.new(trust_store_path: instance.certificates, signer_unit: instance.signer_unit)
  end

  def unreachable(url, error)
    CommonServicesError.new(I18n.t('clients.common_services_query.unreachable', url:, error: error.message))
  end

  def remember(url, key, parsed)
    Rails.cache.write(key, parsed, expires_in: CACHE_DURATION)
  rescue StandardError => e
    Rails.logger.warn(LogLine.t('clients.common_services_query.not_cached', url:, error: e.message))
  end

  # The parser belongs to the key because the Evidence Broker answers both of
  # its queries at one address, and one parser would read back what the other
  # cached. The specification is there for two reasons: a file store, which is
  # what Rails falls back to, outlives a deployment, and answers of a version
  # not asked for must not; and one instance answers in two versions, whose
  # answers differ in shape. The reading format is there for the first of these
  # reasons: an entry is the parser as it read the answer.
  def cache_key(url, parameters, parser, specification)
    seed = [url, parameters.sort, parser.name, specification, parser::READING_FORMAT]

    "common_services/#{Digest::SHA256.hexdigest(seed.to_json)}"
  end

  def connection
    @connection ||= Faraday.new do |builder|
      builder.headers['Accept'] = CommonServicesSpecification::MEDIA_TYPE
      builder.request :retry, max: 2, interval: 0.5, backoff_factor: 2
      builder.response :raise_error
      builder.options.timeout = TIMEOUT
      builder.options.open_timeout = TIMEOUT
      builder.adapter :net_http
    end
  end
end
