module Admin
  module Declaration
    # Every requirement of the catalogue, each with what France declares for it,
    # read where France publishes, and each French type with the formats the Data
    # Service Directory distributes it in. A page that sweeps the catalogue,
    # served in two parts like the other two.
    class RequirementsController < Admin::CommonServices::BaseController
      helper_method :asked_formats

      def index
        return unless listing_asked?

        scope_to_country(country)
        @swept = { @country_catalogue => @country_catalogue.asked_count }
        @declared = @country_catalogue.declared_by(country)
        @distribution_formats = Directories::DistributionFormats.new(country:, data_service_directory:)
        @formats = @distribution_formats.of(@declared.flat_map(&:last).flat_map(&:evidence_types))
        render_fragment 'listing'
      rescue CommonServicesError => e
        render_refusal(e, listing: true)
      end

      private

      def country = Settings.common_services_country_code

      def asked_formats
        @formats.keys.map do |classification|
          DirectoryQueryComponent::Asked.new(accept_version: interface_of(:data_services, country),
            parameters: @distribution_formats.parameters(classification))
        end
      end
    end
  end
end
