module Admin
  module CommonServices
    # The catalogue read by jurisdiction, where `procedures` reads it by code.
    # Both list the same declarations; which of the two a reader wants depends
    # on whether they came with a country in mind or a procedure.
    class CountriesController < BaseController
      def index
        @procedures = catalogue.countries
          .index_with { |code| catalogue.procedures_in(code) }
          .sort_by { |code, _| wording.named_or_code(code) }
      end

      # The pages about one country read it where it publishes: its own
      # instance, when it runs one.
      def show
        @country = params[:code]
        scope_to_country(@country)
        @procedures = @country_catalogue.procedures_in(@country)
      end

      # This country as a requester.
      def procedures
        @country = params[:country_code]
        scope_to_country(@country)
        @procedures = @country_catalogue.procedures_in(@country)

        found!(@procedures.presence)
      end

      # This country as a provider, the other half of its role. The sweep that
      # takes belongs to the catalogue, which knows what a refusal is worth —
      # and it is why the page is served in two parts, `listing_asked?` saying which.
      # The country is read either way: the heading names it from the start.
      #
      # A country running its own instance is swept there, with its
      # `country-code`, on the requirements that instance gives and on no other.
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

      # The same page as `procedures#country`, reached from the other end.
      def procedure = read_declarations
    end
  end
end
