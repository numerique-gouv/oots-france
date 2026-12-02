module Admin
  module Declaration
    # Every requirement of the catalogue, each with what France declares for it,
    # read where France publishes. A page that sweeps the catalogue, served in
    # two parts like the other two.
    class RequirementsController < Admin::CommonServices::BaseController
      def index
        return unless listing_asked?

        scope_to_country(Settings.common_services_country_code)
        @swept = { @country_catalogue => @country_catalogue.asked_count }
        @declared = @country_catalogue.declared_by(Settings.common_services_country_code)
        render_fragment 'listing'
      rescue CommonServicesError => e
        render_refusal(e, listing: true)
      end
    end
  end
end
