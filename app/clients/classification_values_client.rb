# The values a `codelist` question of the Data Service Directory admits, read
# at the address its `sdg:ValueExpression` gives — chapter 3.1.4 §4.4.3.3:
# « Better, to access the classification scheme, or codelist, through the
# ValueExpression which returns the subset of applied values ».
#
# Never cached: the same chapter says « the lifespan of the URI is therefore
# limited to the DSD request », so an address is read at the render that
# received it. And like `CodeListClient`, no failure of this reading reaches a
# controller: a list that cannot be read costs the values alone, the question
# being asked in a text field instead.
#
# The address comes from a directory, and the reading is triggered by requests
# anyone can send: it is followed only to a host whose every address is public,
# at the address verified (`PublicHost`), and abandoned past `MAX_LIST_SIZE`, or
# once `CommonServicesQuery::TIMEOUT` has elapsed since it began, all addresses
# of the host together. The deadline is checked before each address and at each
# chunk: the adapter's timeout bounds a silent wait, not a body sent drop by drop.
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

  class ListTooLarge < StandardError; end
  class ReadingTooLong < StandardError; end
  private_constant :ListTooLarge, :ReadingTooLong

  # `[[name, code], …]` in the order the list publishes them, deprecated codes
  # left out, each named in `language` where the list carries a column for it,
  # failing which in `name-Value`, failing which by its code. `nil` where the
  # list cannot be read, or reads empty. Only an `https://` address is followed,
  # as `R-DSD-ERR-C038` (FATAL) holds it. A failure is only logged, so its
  # reason is composed in the log's language.
  def values(address, language: nil) = LogLine.speaking { read_values(address, language) }

  private

  def read_values(address, language)
    return unreadable(address, I18n.t('clients.classification_values.insecure')) unless secure?(address)

    named(rows(address, language), language).presence ||
      unreadable(address, I18n.t('clients.classification_values.empty'))
  rescue InternalHostError, ListTooLarge, ReadingTooLong => e
    unreadable(address, e.message)
  # Large on purpose: whatever stops the reading — a timeout, a redirect, a body
  # that is not genericode — costs the values and nothing else.
  rescue StandardError => e
    unreadable(address, "#{e.class}: #{e.message}")
  end

  def secure?(address) = address.to_s.match?(EvidenceProviderClassification::SECURE_EXPRESSION)

  def rows(address, language)
    GenericodeParser.new(read(address)).rows(CODE, NAME, DEPRECATED, language_column(language))
  end

  def read(address)
    deadline = monotonic + CommonServicesQuery::TIMEOUT
    addresses = PublicHost.new.verified_addresses(address, refusal: 'clients.classification_values.internal_host')
    PublicHost.first_answering(addresses) do |verified|
      ensure_within(deadline)
      received = +''
      connection(verified).get(address) { |request| request.options.on_data = receiver(received, deadline) }
      received
    end
  end

  def receiver(received, deadline)
    proc do |chunk, size|
      raise ListTooLarge, I18n.t('clients.classification_values.too_large', limit: MAX_LIST_SIZE) if size > MAX_LIST_SIZE

      ensure_within(deadline)
      received << chunk
    end
  end

  def ensure_within(deadline)
    return if monotonic <= deadline

    raise ReadingTooLong, I18n.t('clients.classification_values.too_long', limit: CommonServicesQuery::TIMEOUT)
  end

  def monotonic = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  def named(rows, language)
    rows.reject { |row| row[DEPRECATED].to_s.strip.casecmp?('true') }.filter_map do |row|
      next if row[CODE].blank?

      [row[language_column(language)].presence || row[NAME].presence || row[CODE], row[CODE]]
    end
  end

  def language_column(language) = "name-#{language.to_s.upcase}"

  def unreadable(address, reason)
    Rails.logger.warn(LogLine.t('clients.classification_values.unreadable', address:, reason:))

    nil
  end

  def connection(verified)
    Faraday.new do |builder|
      builder.response :raise_error
      builder.options.timeout = CommonServicesQuery::TIMEOUT
      builder.options.open_timeout = CommonServicesQuery::TIMEOUT
      builder.adapter(:net_http) { |http| http.ipaddr = verified }
    end
  end
end
