module Admin
  module CommonServices
    class RequirementsController < BaseController
      # Rendered whole: the published requirements fit on one page, and the
      # search field filters them in the browser.
      #
      # The countries each card lists are the ones that satisfy it, which the
      # catalogue can only know by sweeping itself — one directory query per
      # requirement, shared with every other page reading that sweep. That sweep
      # is why the page is served in two parts, `listing_asked?` saying which.
      def index
        return unless listing_asked?

        @requirements = catalogue.requirements
        @publishing = catalogue.publishing(@requirements)
        @swept = catalogue.catalogues.index_with { |read| catalogue.swept_count(read) }
        render_fragment 'listing'
      rescue CommonServicesError => e
        render_refusal(e, listing: true)
      end

      # This page is not nested under a requirement: it names one by `id`,
      # where the providers' page receives it as `requirement_id`.
      #
      # The deployment's instance is asked with no country: the parameter is
      # optional on this query, and the response then carries every country's
      # combinations at once — twenty-seven at most, which the search field
      # filters in the browser. A member state running its own instance is
      # asked there, with its `country-code`.
      def show
        @requirement = found!(catalogue.requirement(params[:id]))
        @by_country = weighed_by_country
        @types_count = @by_country.sum { |_, _, weight| weight }
        @asked_about = catalogue.asked_about(@requirement.uuid)
      end

      # What imposes it, on a page of its own: that is the other role, and the
      # requirement's own page already answers the first one end to end.
      def procedures
        @requirement = requirement
      end

      # One provider country of the page above, at an address of its own. A
      # country the deployment's instance answers for is read from the answer
      # the requirement's page read, which names no country; one running its
      # own instance is asked there, with its `country-code`.
      #
      # A country that declared `NoMatch` is not listed among those satisfying
      # the requirement, and no page therefore leads here for it — but its
      # declaration is what this page exists to show, so the address answers.
      def country
        @requirement = requirement
        @country = params[:country_code]
        scope_to_country(@country)
        @lists = found!(catalogue.lists_in(@requirement.uuid, @country).presence)
        @asked_about = catalogue.asked_about(@requirement.uuid, catalogues: shown)
      end

      private

      def by_country = catalogue.lists(@requirement.uuid).group_by(&:country).sort_by { |country, _| country.to_s }

      # Each country carries the weight its card announces, worked out once: the
      # heading is nothing but the sum of those weights, and `filter.js` recomputes
      # it from them as soon as the page loads. One value read twice, therefore,
      # rather than two expressions left to agree — which is the whole of what
      # `EvidenceTypeList.distinct_evidence_types` is asked here.
      def weighed_by_country
        by_country.map { |country, lists| [country, lists, EvidenceTypeList.distinct_evidence_types(lists).size] }
      end
    end
  end
end
