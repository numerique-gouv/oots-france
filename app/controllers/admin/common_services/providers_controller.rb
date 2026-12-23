module Admin
  module CommonServices
    # The Data Service Directory refuses a query missing the evidence type or the country
    # (`DSD:ERR:0003`). The country is the one publishing the evidence type — its Semantic
    # Repository identifier carries it, `…/evidencetypeclassifications/IT/5f1faf2e…` — and asking
    # another country for it can only come back empty.
    class ProvidersController < BaseController
      def index
        @list = found!(catalogue.publishing_list(requirement.uuid, params[:id]))
        @evidence_type = @list.evidence_types.find { |type| type.uuid == params[:id] }
        @country = @list.country

        ask_the_directory
      end

      private

      def ask_the_directory
        @data_services = data_service_directory.data_services(
          evidence_type_classification: @evidence_type.id, country_code: @country,
        )
      rescue CommonServicesError => e
        raise if e.outage?

        @refusal = e
      end
    end
  end
end
