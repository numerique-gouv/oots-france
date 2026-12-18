# The values a `codelist` question of the Data Service Directory admits, read
# at the address its `sdg:ValueExpression` gives — chapter 3.1.4 §4.4.3.3:
# « Better, to access the classification scheme, or codelist, through the
# ValueExpression which returns the subset of applied values ».
#
# Where that list cannot be read, the whole list of the Member State is read
# instead at the Semantic Repository, the other way the same paragraph gives:
# « via the SR with all values included using the schemeID […] and adding
# "?redirect=yes" as postfix ». Its redirection leads to the access URL of the
# distribution (chapter 3.3.2 §2.3), on `code.europa.eu` a page that renders
# the file: the file itself is read at its `/-/raw/` address.
#
# Never cached: chapter 3.1.4 says « the lifespan of the URI is therefore
# limited to the DSD request », so an address is read at the render that
# received it. And like `CodeListClient`, no failure of this reading reaches a
# controller: a list that cannot be read costs the values alone, the question
# being asked in a text field instead.
#
# Both addresses come from a directory, and the reading is triggered by requests
# anyone can send: each is followed only to a host whose every address is
# public, at the address verified (`PublicHost`), and abandoned past
# `MAX_LIST_SIZE`, or once `CommonServicesQuery::TIMEOUT` has elapsed since
# that list began to be read, all addresses of the host and every redirection
# together. The deadline is checked before each address and at each chunk: the
# adapter's timeout bounds a silent wait, not a body sent drop by drop.
class ClassificationValuesClient
  # The columns the template of chapter 3.1.4 §4.4.3.3 gives such a list: the
  # code, its name « in a Latin script, preferably English », whether it « is no
  # longer active », and one name per further language.
  CODE = 'code'.freeze
  NAME = 'name-Value'.freeze
  DEPRECATED = 'deprecated'.freeze

  # Chapter 3.1.4 fixes no size for a list; this is the ceiling
  # `ApiParticulierClient` sets on an attestation.
  MAX_LIST_SIZE = 25_000_000

  # No chapter bounds the redirections of the Semantic Repository.
  MAX_REDIRECTIONS = 3
  RAW_FILE_HOST = 'code.europa.eu'.freeze
  FILE_PAGE = %r{(?:/-)?/blob/}

  class Unreadable < StandardError; end
  private_constant :Unreadable

  # `[[name, code], …]` in the order the list publishes them, deprecated codes
  # left out, each named in `language` where the list carries a column for it,
  # failing which in `name-Value`, failing which by its code. `nil` where
  # neither the list at `address` nor the one `scheme` designates can be read,
  # or reads empty. Only an `https://` address is followed, as `R-DSD-ERR-C038`
  # (FATAL) holds it. A failure is only logged, so its reason is composed in the
  # log's language.
  def values(address, scheme:, language: nil) = LogLine.speaking { read_values(address, scheme, language) }

  private

  def read_values(address, scheme, language)
    values, reason = attempt { list_values(address, language) }
    return values if values

    repository = "#{scheme}?redirect=yes"
    fallback, repository_reason = attempt { repository_values(scheme, repository, language) }
    log_unreadable(address, reason, repository, repository_reason)
    fallback
  end

  # Large on purpose: whatever stops the reading — a timeout, a refused
  # redirection, a body that is not genericode — costs the values and nothing
  # else.
  def attempt
    [yield, nil]
  rescue StandardError => e
    [nil, reason(e)]
  end

  def reason(error)
    error.is_a?(Unreadable) || error.is_a?(InternalHostError) ? error.message : "#{error.class}: #{error.message}"
  end

  def list_values(address, language)
    unreadable!(:insecure) unless secure?(address)

    named_values(read(address, new_deadline).last, language)
  end

  def repository_values(scheme, repository, language)
    unreadable!(:not_repository) unless repository_list?(scheme)

    named_values(follow(repository, new_deadline), language)
  end

  def follow(address, deadline, redirections = 0)
    address = raw_file(address)
    response, received = read_naming(address, deadline)
    location = response.headers['Location']
    return received unless response.status.between?(300, 399) && location

    unreadable!(:too_many_redirections, limit: MAX_REDIRECTIONS) if redirections == MAX_REDIRECTIONS
    following = URI.join(address, location).to_s
    unreadable!(:at, address: following, reason: I18n.t('clients.classification_values.insecure')) unless secure?(following)

    follow(following, deadline, redirections + 1)
  end

  # Up to four addresses are read for this list, and its one log line names the
  # first: the reason names the one that failed.
  def read_naming(address, deadline)
    read(address, deadline)
  rescue StandardError => e
    unreadable!(:at, address:, reason: reason(e))
  end

  # `R-DSD-ERR-C033` (FATAL), on the `schemeID` of a question a `DSD:ERR:0005`
  # asks: « MUST use the scheme
  # https://sr.oots.tech.ec.europa.eu/codelists/[CountryCode]/[ShortName] », its
  # schematron reading `[A-Z]{2}/[A-Za-z0-9]{2,50}`, the midfix naming the
  # environment — here the one this deployment reads. No other scheme is read.
  def repository_list?(scheme)
    repository = Regexp.escape(SemanticRepositoryAsset.base_url(Settings.common_services_environment))
    scheme.to_s.match?(%r{\A#{repository}/codelists/[A-Z]{2}/[A-Za-z0-9]{2,50}\z})
  end

  # Chapter 3.3.2 gives the distributions of the Semantic Repository as pages of
  # `code.europa.eu`, which render the file in HTML: `/-/raw/` serves it as such.
  def raw_file(address)
    uri = URI.parse(address)
    return address unless uri.host == RAW_FILE_HOST && uri.path.match?(FILE_PAGE)

    uri.path = uri.path.sub(FILE_PAGE, '/-/raw/')
    uri.to_s
  end

  def secure?(address) = address.to_s.match?(EvidenceProviderClassification::SECURE_EXPRESSION)

  def new_deadline = monotonic + CommonServicesQuery::TIMEOUT

  def named_values(list, language)
    rows = GenericodeParser.new(list).rows(CODE, NAME, DEPRECATED, language_column(language))
    named(rows, language).presence || unreadable!(:empty)
  end

  # Faraday follows no redirection, and `raise_error` lets a 3XX through.
  def read(address, deadline)
    PublicHost.new.connect(address, refusal: 'clients.classification_values.internal_host',
      timeout: CommonServicesQuery::TIMEOUT, middleware: ->(builder) { builder.response :raise_error }) do |connection|
      ensure_within(deadline)
      received = +''
      response = connection.get(address) { |request| request.options.on_data = receiver(received, deadline) }
      [response, received]
    end
  end

  def receiver(received, deadline)
    proc do |chunk, size|
      unreadable!(:too_large, limit: MAX_LIST_SIZE) if size > MAX_LIST_SIZE

      ensure_within(deadline)
      received << chunk
    end
  end

  def ensure_within(deadline)
    unreadable!(:too_long, limit: CommonServicesQuery::TIMEOUT) if monotonic > deadline
  end

  def monotonic = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  def named(rows, language)
    rows.reject { |row| row[DEPRECATED].to_s.strip.casecmp?('true') }.filter_map do |row|
      next if row[CODE].blank?

      [row[language_column(language)].presence || row[NAME].presence || row[CODE], row[CODE]]
    end
  end

  def language_column(language) = "name-#{language.to_s.upcase}"

  def unreadable!(reason, **) = raise(Unreadable, I18n.t("clients.classification_values.#{reason}", **))

  def log_unreadable(address, reason, repository, repository_reason)
    key = repository_reason ? 'unreadable_everywhere' : 'read_from_repository'
    Rails.logger.warn(LogLine.t("clients.classification_values.#{key}", address:, reason:, repository:, repository_reason:))
  end
end
