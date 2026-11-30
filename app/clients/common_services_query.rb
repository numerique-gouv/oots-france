# The query transaction the Evidence Broker and the Data Service Directory
# share: a `GET «base»/rest/search?queryId=…`, answered with a RegRep document
# (chapter 3.6.2).
#
# Cached because the data is close to static and three of these calls sit on
# the path of every evidence request. Chapter 3.4 recommends a caching proxy
# for the same reason, but the acceptance instance sends no `Cache-Control`,
# `ETag` or `Expires`: freshness cannot be derived from the answer, so it is
# chosen here.
class CommonServicesQuery
  SEARCH_PATH = 'rest/search'.freeze

  # `fresh` asks the directory every time, the cache being written but never
  # read: what a submission would replace must be read as it is now, an answer
  # an hour old making a difference that would have France submit blind
  # (chapter 3.6.3 §3.1).
  #
  # Without `instance`, each query goes to the instance its `country-code`
  # designates (chapter 3.4 §3). Without `signature`, each answer is verified
  # against the certificates of the instance that gave it.
  def initialize(service, instance: nil, signature: nil, connection: nil, fresh: false)
    @service = service
    @instance = instance
    @signature = signature
    @signatures = {}
    @connection = connection
    @fresh = fresh
  end

  # Read and write rather than `fetch`, so that what is written is decided
  # after the answer has been read: the parser is what tells a refusal from an
  # answer, and a refusal must not be written. It arrives with the same 200 and
  # the same valid signature as an answer, and cached it would keep serving a
  # directory's passing failure for the whole freshness window, long after the
  # directory recovered.
  def search(parameters, parser:)
    instance = instance_for(parameters)
    endpoint = url(instance)
    key = cache_key(endpoint, parameters, parser)
    cached = Rails.cache.read(key) unless @fresh
    return parser.new(cached) if cached

    body = read(parameters, instance:)
    parsed = parser.new(body)
    remember(endpoint, key, body)

    parsed
  end

  # The body the directory answers now, its signature checked, the cache
  # neither read nor written: what a copy of the directories keeps, refusals
  # included.
  #
  # Chapter 3.6.2 §2.5 has the body read whatever the status: an instance may
  # refuse with a 400 carrying a signed RegRep refusal, which is then verified
  # and read like any other answer. Anything else under an error status — an
  # answer claiming success included — is an outage, and is never cached.
  def read(parameters, instance: instance_for(parameters))
    endpoint = url(instance)
    body, headers = begin
      response = connection.get(endpoint, parameters)
      [response.body, response.headers]
    rescue Faraday::Error => e
      raise unreachable(endpoint, e) unless CommonServicesResponseParser.refusal?(e.response&.dig(:body))

      [e.response[:body], e.response[:headers] || {}]
    end

    verify!(body, headers, instance)
    body
  end

  private

  def instance_for(parameters)
    @instance || CommonServicesInstance.new(@service, country: country_code(parameters))
  end

  def country_code(parameters) = parameters.stringify_keys['country-code']

  def url(instance) = "#{instance.base_url.chomp('/')}/#{SEARCH_PATH}"

  def verify!(body, headers, instance)
    signature_for(instance).verify!(body:, digest: headers['digest'], signature: headers['oots-response-sig'])
  end

  # One per trust store, so that this object reads each once and not at every query.
  def signature_for(instance)
    return @signature if @signature

    @signatures[instance.certificates] ||= CommonServicesSignature.new(trust_store_path: instance.certificates)
  end

  def unreachable(url, error)
    CommonServicesError.new(I18n.t('clients.common_services_query.unreachable', url:, error: error.message))
  end

  # A cache is an optimisation: one that cannot be written must not cost the
  # answer that was already obtained.
  def remember(url, key, body)
    Rails.cache.write(key, body, expires_in: Settings.common_services_cache_duration)
  rescue StandardError => e
    Rails.logger.warn(LogLine.t('clients.common_services_query.not_cached', url:, error: e.message))
  end

  # The parser belongs to the key because nothing in this signature stops a
  # caller from asking two parsers the same question — the Evidence Broker
  # answers both of its queries at one address — and one would then read back
  # what the other cached. Its two queries differ by their parameters today, so
  # this guards a shape rather than a live collision. The specification is
  # there for another reason: a file store, which is what Rails falls back to,
  # outlives a deployment, and answers of a version no longer asked for must
  # not.
  def cache_key(url, parameters, parser)
    seed = [url, parameters.sort, parser.name, CommonServicesSpecification::IDENTIFIER]

    "common_services/#{Digest::SHA256.hexdigest(seed.to_json)}"
  end

  # Lazily, so the timeouts are read now and not when the file loads.
  def connection
    @connection ||= Faraday.new do |builder|
      builder.headers['Accept'] = CommonServicesSpecification::MEDIA_TYPE
      builder.headers['Accept-Version'] = CommonServicesSpecification::IDENTIFIER
      builder.request :retry, max: 2, interval: 0.5, backoff_factor: 2
      builder.response :raise_error
      builder.options.timeout = Settings.common_services_timeout
      builder.options.open_timeout = Settings.common_services_timeout
      builder.adapter :net_http
    end
  end
end
