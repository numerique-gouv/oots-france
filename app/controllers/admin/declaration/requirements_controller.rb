module Admin
  module Declaration
    class RequirementsController < Admin::CommonServices::BaseController
      include ShowsSubmissionStatus
      include ReadsFrenchDeclaration

      helper_method :asked_formats, :editable_type?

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

      def data_service_directory
        @data_service_directory ||=
          DataServiceDirectoryClient.new(query: CommonServicesQuery.new(CommonServicesInstance::DATA_SERVICE_DIRECTORY, fresh: reread?))
      end

      def editable_type?(type) = editable? && @distribution_formats.services_count(type.id) == 1

      def asked_formats
        @formats.keys.map do |classification|
          DirectoryQueryComponent::Asked.new(accept_version: interface_of(:data_services, country),
            parameters: @distribution_formats.parameters(classification))
        end
      end
    end
  end
end
