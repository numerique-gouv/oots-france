module Admin
  module Declaration
    # Every requirement of the catalogue, each with what France declares for it,
    # read where France publishes, and each French type with the formats the Data
    # Service Directory distributes it in. A page that sweeps the catalogue,
    # served in two parts like the other two.
    #
    # `relue` reads the directories past the cache, where the end of a
    # submission sends the administrator: what they publish may have just
    # changed.
    class RequirementsController < Admin::CommonServices::BaseController
      include ShowsSubmissionStatus

      helper_method :asked_formats, :editable?, :editable_type?, :reread?, :submission_status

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

      def reread? = params[:relue].present?

      # Where the last submission stands, said above the listing.
      def submission_status = @submission_status ||= LcmSubmissionStatus.latest

      def evidence_broker
        @evidence_broker ||= EvidenceBrokerClient.new(query: CommonServicesQuery.new(CommonServicesInstance::EVIDENCE_BROKER, fresh: reread?))
      end

      def data_service_directory
        @data_service_directory ||=
          DataServiceDirectoryClient.new(query: CommonServicesQuery.new(CommonServicesInstance::DATA_SERVICE_DIRECTORY, fresh: reread?))
      end

      # What a submission can carry from here: France's own declaration, read
      # by an administrator. A type changes with its one data service.
      def editable? = named_administrator? && country == ::Declaration::COUNTRY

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
