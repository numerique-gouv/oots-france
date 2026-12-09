# Which instance of a Common Service to query, and which certificates its
# answers are signed under.
#
# Chapter 3.4 lets every member state answer with the Commission's instance or
# with its own, and publishes the answer as a NAPTR record per country. Building
# the URL from the template instead would be wrong: production resolves to
# `https://query.cs.oots.tech.ec.europa.eu/`, which carries no `prod` segment.
class CommonServicesInstance
  EVIDENCE_BROKER = 'eb'.freeze
  DATA_SERVICE_DIRECTORY = 'dsd'.freeze

  # Chapter 3.4 fixes the major version of the interface at `v1`. The record
  # for `v2` is published beside it and resolves to the same instance.
  MAJOR_VERSION = 'v1'.freeze

  # Chapter 3.4 §3: « "acc" shall be used for acceptance environment and
  # "prod" for the production use ».
  ACCEPTANCE = 'acc'.freeze
  PRODUCTION = 'prod'.freeze

  # RFC 4848 substitution expression. The flag is `U`, so the replacement is
  # the URI itself rather than a name to resolve further.
  SUBSTITUTION = /\A!\.\*!(?<uri>.+)!\z/

  # RFC 3403 §4.1: « The case of the alphabetic characters is not
  # significant », and chapter 3.4 writes it `u`.
  TERMINAL_FLAG = 'U'.freeze

  # What went wrong, for a reader that tells the cases apart; every other
  # caller rescues `CommonServicesError` alone.
  class NoRecord < CommonServicesError; end
  class DnsFailure < CommonServicesError; end
  class RefusedRecord < CommonServicesError; end

  # Chapter 3.4 §5 has each instance carry its signing certificate chain, per
  # geography and environment. A pair absent here is answered by the
  # Commission's trust store for that environment.
  #
  # Italy's acceptance and production certificates are pinned as read in its
  # own answers. Stub, tracked as OOTS-327.
  DECLARED_CERTIFICATES = {
    %w[IT acc] => 'config/certificats/services_communs_it_acc.pem',
    %w[IT prod] => 'config/certificats/services_communs_it_prod.pem',
  }.freeze

  # The Commission's trust store, one per environment of the directories.
  COMMISSION_CERTIFICATES = {
    ACCEPTANCE => 'config/certificats/services_communs_acc.pem',
    PRODUCTION => 'config/certificats/services_communs_prod.pem',
  }.freeze

  # The unit the « CS Sealing QCert » profile of chapter 3.6.2 §2.7 gives the
  # Commission's sealing certificate, `organizationalUnitName` « OOTS ». The
  # chapter asks no client to check it: requiring it is a local hardening, since
  # the Commission's trust stores are roots under which any of its certificates
  # verifies, whatever it was issued for.
  COMMISSION_SIGNER_UNIT = 'OOTS'.freeze

  # The production instances, whatever environment the deployment exchanges
  # in: what the public page of available evidence reads. The proxy URLs of
  # `Settings.common_services_base_url` stand in for the deployment's own
  # environment, and are not consulted.
  def self.production(service) = new(service, environment: PRODUCTION)

  # Case ignored, as the DNS name built on the same segment ignores it. An
  # environment chapter 3.4 does not name has no trust store, which is the
  # deployment's fault to name rather than a `KeyError` to propagate.
  def self.commission_certificates(environment)
    path = COMMISSION_CERTIFICATES.fetch(environment.to_s.downcase) do
      raise ConfigurationError, I18n.t('clients.common_services_instance.unknown_environment', environment:)
    end

    Rails.root.join(path).to_s
  end

  # `country` is the `country-code` of the query, which chapter 3.4 §3 has
  # instantiate the template as it is sent — `EL` for Greece, never an ISO code
  # recomputed. A query naming none goes to the deployment's own country.
  def initialize(service, environment: nil, country: nil)
    @service = service
    @environment = environment
    @country = country.presence || Declaration::COUNTRY
  end

  def base_url
    return configured_base_url if configured_base_url

    Rails.cache.fetch("common_services/instance/#{name}", expires_in: CommonServicesQuery::CACHE_DURATION) do
      resolve
    end
  end

  def name
    format(
      '%<country>s.%<service>s.%<version>s.cs.%<environment>s.oots.tech.ec.europa.eu',
      country: @country.downcase,
      service: @service,
      version: MAJOR_VERSION,
      environment:,
    )
  end

  # The trust store the answers of this instance verify against. A configured
  # proxy URL stands for the deployment's own instance whatever the country,
  # so its answers are the Commission's.
  def certificates
    return Rails.root.join(declared_certificates).to_s if declared_certificates

    self.class.commission_certificates(environment)
  end

  # The unit the leaf certificate of an answer must carry, or none where the
  # instance's own certificates are pinned.
  def signer_unit = (COMMISSION_SIGNER_UNIT unless declared_certificates)

  # A resolver timing out on this record, as the `DnsFailure` a reader that
  # sets the country aside expects: `records` rescues `ResolvError` alone, and
  # `Resolv::ResolvTimeout` is not one.
  def timed_out(error)
    DnsFailure.new(I18n.t('clients.common_services_instance.dns_failure', name:, error: "#{error.class}: #{error.message}"))
  end

  # The record as DNS answers it now, past the cache `base_url` puts in front.
  def resolve
    record = preferred(records)
    raise NoRecord, I18n.t('clients.common_services_instance.no_record', name:) if record.nil?

    uri = record.regexp[SUBSTITUTION, :uri]
    raise RefusedRecord, I18n.t('clients.common_services_instance.unreadable_record', name:, record: record.regexp) if uri.nil?

    secure(uri)
  end

  private

  def environment = @environment || Settings.common_services_environment

  def configured_base_url = (Settings.common_services_base_url(@service) unless @environment)

  def declared_certificates = (DECLARED_CERTIFICATES[[@country.upcase, environment.to_s.downcase]] unless configured_base_url)

  # The record is the country's: a plain-http one would send the parameters of
  # the query in clear to a correspondent's server.
  def secure(uri)
    return uri if uri.start_with?('https://')

    raise RefusedRecord, I18n.t('clients.common_services_instance.insecure_record', name:, uri:)
  end

  # `raise_timeout_errors`, because it is off by default and `Resolv` then
  # swallows its own exhaustion error: a filtered resolver would return an
  # empty list, reported below as a country that published no record — sending
  # the reader to the Commission for a registration that is not the problem.
  #
  # Merged into the default configuration rather than passed alone: a bare
  # hash leaves `Resolv` with no nameserver but `0.0.0.0`, which resolves
  # nothing at all.
  def records
    Resolv::DNS.open(Resolv::DNS::Config.default_config_hash.merge(raise_timeout_errors: true)) do |dns|
      dns.getresources(name, Resolv::DNS::Resource::IN::NAPTR)
    end
  rescue Resolv::ResolvError => e
    raise DnsFailure, I18n.t('clients.common_services_instance.dns_failure', name:, error: e.message)
  end

  # RFC 3403 orders by `order` first, then by `preference` within it.
  def preferred(found)
    found.select { |record| record.flags.casecmp?(TERMINAL_FLAG) }
      .min_by { |record| [record.order, record.preference] }
  end
end
