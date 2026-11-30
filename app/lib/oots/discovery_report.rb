module Oots
  # Resolves the discovery record of the Evidence Broker and of the Data
  # Service Directory of every OOTS country, in acceptance and in production,
  # the way the application does when it queries a directory — and says what
  # each answered. The Commission's « Common Services readiness indicators »
  # ask for these 120 lookups, plus `EU` in acceptance « as this may be used for
  # some testing services ».
  #
  # Each name is resolved now: `resolve` bypasses the resolution cache, and
  # naming `environment:` sets the deployment's proxy URLs aside.
  class DiscoveryReport
    SERVICES = [CommonServicesInstance::EVIDENCE_BROKER, CommonServicesInstance::DATA_SERVICE_DIRECTORY].freeze
    ENVIRONMENTS = [CommonServicesInstance::ACCEPTANCE, CommonServicesInstance::PRODUCTION].freeze
    EU = 'EU'.freeze
    COUNTRIES = (IdentifierScheme::OOTS_COUNTRIES - [EU]).freeze

    # Chapter 3.4 §2 hosts a country's services « either in the Commission
    # instance or in an instance provided by the Member State », and names no
    # host to tell them apart by: the Commission's domain is a local reading.
    COMMISSION_DOMAIN = 'ec.europa.eu'.freeze

    FAILURES = {
      CommonServicesInstance::NoRecord => :absent,
      CommonServicesInstance::DnsFailure => :dns_failure,
      CommonServicesInstance::RefusedRecord => :refused,
    }.freeze
    OUTCOMES = (%i[commission national] + FAILURES.values).freeze

    Line = Data.define(:environment, :service, :country, :outcome, :detail) do
      def eu? = country == EU

      # `EU` publishing nothing is a warning: the indicator counts 120 lookups,
      # and chapter 3.4 requires no `eu.*` record.
      def warning? = eu? && outcome == :absent

      def failed? = FAILURES.value?(outcome) && !warning?
    end

    def lines
      @lines ||= targets.map { |environment, service, country| line(environment, service, country) }
    end

    def failed? = lines.any?(&:failed?)

    def to_s
      eu, countries = lines.partition(&:eu?)
      [table, '', *tally(countries, 'countries'), *tally(eu, 'eu')].join("\n")
    end

    private

    def targets
      countries = ENVIRONMENTS.product(SERVICES, COUNTRIES)
      countries + [CommonServicesInstance::ACCEPTANCE].product(SERVICES, [EU])
    end

    def line(environment, service, country)
      url = CommonServicesInstance.new(service, environment:, country:).resolve
      Line.new(environment:, service:, country:, outcome: commission?(url) ? :commission : :national, detail: url)
    rescue *FAILURES.keys => e
      Line.new(environment:, service:, country:, outcome: FAILURES.fetch(e.class), detail: e.message)
    end

    def commission?(url)
      host = URI.parse(url).host.to_s.downcase.delete_suffix('.')
      host == COMMISSION_DOMAIN || host.end_with?(".#{COMMISSION_DOMAIN}")
    rescue URI::InvalidURIError
      false
    end

    def table
      rows = [headers] + lines.map { |line| row(line) }
      widths = rows.transpose.map { |column| column.map(&:length).max }
      rows.map { |cells| aligned(cells, widths) }.join("\n")
    end

    def aligned(cells, widths) = cells.zip(widths).map { |cell, width| cell.ljust(width) }.join('  ').rstrip

    def headers
      %w[environment service country outcome detail].map { |column| I18n.t("lib.oots.discovery_report.headers.#{column}") }
    end

    def row(line)
      outcome = outcome_label(line.outcome)
      outcome = I18n.t('lib.oots.discovery_report.warning', outcome:) if line.warning?
      [line.environment, line.service, line.country, outcome, line.detail]
    end

    def tally(group, heading)
      counts = group.map(&:outcome).tally
      outcome_lines = OUTCOMES.map do |outcome|
        I18n.t('lib.oots.discovery_report.tally.line', outcome: outcome_label(outcome), count: counts.fetch(outcome, 0))
      end
      [I18n.t("lib.oots.discovery_report.tally.#{heading}", count: group.size), *outcome_lines]
    end

    def outcome_label(outcome) = I18n.t("lib.oots.discovery_report.outcomes.#{outcome}")
  end
end
