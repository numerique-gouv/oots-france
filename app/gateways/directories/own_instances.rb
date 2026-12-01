module Directories
  # The member states that run their own instance of the Evidence Broker.
  #
  # No directory lists them. Chapter 3.4 §3 has every member state publish a
  # NAPTR record per service, and « all the DNS records for these Member States
  # [those without an instance of their own] resolve to the same value »: a
  # country whose record resolves elsewhere than the deployment's country's
  # runs its own, and its data is looked up there and only there (§2, « These
  # options are exclusive »).
  #
  # A country with no record has no instance of its own. A country whose record
  # cannot be read is held as one whose instance could not be read: its data is
  # in neither place the console can reach, and saying so beats showing what
  # the Commission's instance may still hold on it.
  class OwnInstances
    SERVICE = CommonServicesInstance::EVIDENCE_BROKER

    # `country_codes` is called at the first question that needs every country;
    # `own?` resolves the one country it is asked about.
    def initialize(country_codes:)
      @country_codes = country_codes
      @resolved = {}
    end

    # `{ 'IT' => base_url }`, in the order of their codes.
    def readable = in_state(:own)

    # `{ 'XX' => CommonServicesError }`, in the order of their codes.
    def unreadable = in_state(:unreadable)

    def codes = readable.keys + unreadable.keys

    # Whether one country runs its own instance; raises the error of its record
    # when it cannot be read.
    def own?(code)
      state, value = resolution(code)
      raise value if state == :unreadable

      state == :own
    end

    private

    # A proxy URL put in front of the Evidence Broker stands for every country
    # (`CommonServicesInstance#base_url`), so nothing is resolved behind it.
    def configured? = Settings.common_services_base_url(SERVICE).present?

    def in_state(wanted) = resolved_all.select { |_, (state, _)| state == wanted }.transform_values(&:last)

    def resolved_all
      return {} if configured?

      pending = candidates.reject { |code| @resolved.key?(code) }
      resolve_in_parallel(pending)
      candidates.index_with { |code| @resolved.fetch(code) }
    end

    def candidates = @candidates ||= (Array(@country_codes.call) - [home_code]).uniq.sort

    # Only the countries tried are resolved: the code comes from an address, and
    # anything else is answered by the page's 404. The deployment's record is
    # resolved first, so that its failure is not reported as this country's.
    def resolution(code)
      return [:hosted] if configured? || candidates.exclude?(code)

      home_url
      @resolved[code] ||= resolve(code)
    end

    # One thread per country, so that thirty records cost one delay of the
    # resolver and not thirty, the first time a page is opened.
    def resolve_in_parallel(codes)
      return if codes.empty?

      home_url
      threads = codes.map { |code| Thread.new { [code, resolve(code)] } }
      @resolved.merge!(threads.to_h(&:value))
    end

    def resolve(code)
      url = CommonServicesInstance.new(SERVICE, country: code).base_url
      url == home_url ? [:hosted] : [:own, url]
    rescue CommonServicesInstance::NoRecord
      [:hosted]
    rescue CommonServicesError => e
      [:unreadable, e]
    end

    def home_code = Settings.common_services_country_code.upcase

    # Raised as it is: without it, nothing on the page can be read.
    def home_url = @home_url ||= CommonServicesInstance.new(SERVICE).base_url
  end
end
