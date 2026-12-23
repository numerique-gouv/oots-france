# The code lists published with the TDD (chapter 3.5.1).
#
# The distribution of each list is a genericode file in the Commission's own Git
# repository, tagged with the TDD version this deployment targets.
#
# An empty answer is not written to the cache, a passing outage having no
# business being served for the whole freshness window.
class CodeListClient
  BASE = 'https://code.europa.eu/oots/tdd/tdd_chapters/-/raw/2.0.1/OOTS-EDM/codelists/OOTS'.freeze

  PROCEDURES = "#{BASE}/Procedures-CodeList.gc".freeze
  COUNTRIES = "#{BASE}/OOTS_Country-CodeList.gc".freeze

  # The procedures carry one column per language of the Union and publish
  # the English original in the unlanguaged `name-Value`, there being no
  # `name-EN`; the countries carry the two names ISO 3166 gives them.
  NAME_COLUMNS = {
    PROCEDURES => { fr: 'name-FR', en: 'name-Value' },
    COUNTRIES => { fr: 'french', en: 'name' },
  }.freeze

  def initialize(connection: nil)
    @connection = connection
  end

  def procedure_names(lang: :fr) = names(PROCEDURES, lang)

  # ISO 3166 names a country with its article in brackets — « Autriche (l') »,
  # « Belgique (la) » — which reads as a footnote in a table cell.
  ARTICLE = /\s*\((?<article>[^)]*)\)\z/

  def country_names(lang: :fr) = names(COUNTRIES, lang).transform_values { |name| name.sub(ARTICLE, '') }

  def country_articles = names(COUNTRIES, :fr).transform_values { |name| name[ARTICLE, :article] }

  private

  # Outside the rescue of the reading: the `KeyError` of a language this client
  # does not publish is a mistake of the caller, not an unreadable directory.
  def names(list, lang)
    column = NAME_COLUMNS.fetch(list).fetch(lang)
    key = "code_lists/#{File.basename(list, '.gc')}/#{lang}"
    cached = Rails.cache.read(key)
    return cached if cached

    read(list, column).tap { |names| remember(key, names) if names.any? }
  end

  def read(list, column)
    body = connection.get(list).body
    names = GenericodeParser.new(body).names(code_column: 'code', name_column: column)

    # A response that yields nothing raises nothing: without this line, a code
    # list the Commission has moved or restructured would empty every name from
    # the console without leaving a trace.
    Rails.logger.warn(LogLine.t('clients.code_list.nothing_read', list:)) if names.empty?

    names
  # Large on purpose: every page reading a name says what it says without one, so no
  # failure of this reading — not a timeout, not a redirect, not a file that
  # stopped being genericode — has any business reaching a controller.
  rescue StandardError => e
    Rails.logger.warn("Liste de codes illisible (#{list}) : #{e.message}")
    {}
  end

  def remember(key, names)
    Rails.cache.write(key, names, expires_in: CommonServicesQuery::CACHE_DURATION)
  rescue StandardError => e
    Rails.logger.warn("Liste de codes non mise en cache (#{key}) : #{e.message}")
  end

  def connection
    @connection ||= Faraday.new do |builder|
      builder.response :raise_error
      builder.options.timeout = CommonServicesQuery::TIMEOUT
      builder.options.open_timeout = CommonServicesQuery::TIMEOUT
      builder.adapter :net_http
    end
  end
end
