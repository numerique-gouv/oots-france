module Admin
  module CommonServices
    class CountriesController < BaseController
      def index
        @procedures = catalogue.countries
          .index_with { |code| catalogue.procedures_in(code) }
          .sort_by { |code, _| wording.named_or_code(code) }
      end

      def show
        @country = params[:code]
        scope_to_country(@country)
        @procedures = @country_catalogue.procedures_in(@country)
      end

      def procedures
        @country = params[:country_code]
        scope_to_country(@country)
        @procedures = @country_catalogue.procedures_in(@country)

        found!(@procedures.presence)
      end

      def requirements
        @country = params[:country_code]
        return unless listing_asked?

        scope_to_country(@country)
        @swept = { @country_catalogue => @country_catalogue.asked_count }
        @published = @country_catalogue.published_in(@country)
        render_fragment 'requirements_listing'
      rescue CommonServicesError => e
        render_refusal(e, listing: true)
      end

      def procedure = read_declarations
    end
  end
end
