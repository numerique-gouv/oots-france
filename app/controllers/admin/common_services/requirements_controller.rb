module Admin
  module CommonServices
    class RequirementsController < BaseController
      def index
        return unless listing_asked?

        @requirements = catalogue.requirements
        @publishing = catalogue.publishing(@requirements)
        @swept = catalogue.catalogues.index_with { |read| catalogue.swept_count(read) }
        render_fragment 'listing'
      rescue CommonServicesError => e
        render_refusal(e, listing: true)
      end

      def show
        @requirement = found!(catalogue.requirement(params[:id]))
        @by_country = weighed_by_country
        @types_count = @by_country.sum { |_, _, weight| weight }
        @asked_about = catalogue.asked_about(@requirement.uuid)
      end

      def procedures
        @requirement = requirement
      end

      def country
        @requirement = requirement
        @country = params[:country_code]
        scope_to_country(@country)
        @lists = found!(catalogue.lists_in(@requirement.uuid, @country).presence)
        @asked_about = catalogue.asked_about(@requirement.uuid, catalogues: shown)
      end

      private

      def by_country = catalogue.lists(@requirement.uuid).group_by(&:country).sort_by { |country, _| country.to_s }

      def weighed_by_country
        by_country.map { |country, lists| [country, lists, EvidenceTypeList.distinct_evidence_types(lists).size] }
      end
    end
  end
end
