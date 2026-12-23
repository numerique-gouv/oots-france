module Admin
  module Demo
    # `::Demo::` and not `Demo::`: this file lives in `Admin::Demo`, which would otherwise answer
    # for the name.
    class CardsController < Admin::BaseController
      include HoldsDemoJourney

      rescue_from CommonServicesError, with: :report_unreachable_catalogue

      def create
        return head :unprocessable_content unless requirement_uuid.match?(SemanticRepositoryAsset::UUID)
        return back_to_the_card if carried?

        add(Directories::Catalogue.new.requirement(requirement_uuid))
      rescue ActiveRecord::RecordNotUnique
        back_to_the_card
      end

      def destroy
        ::Demo::Card.added(journey.id).where(requirement_uuid:).delete_all
        return redirect_to(demo_path(:documents)) unless fragment_asked?

        mark_as_fragment
        head :no_content
      end

      private

      def requirement_uuid = params[:requirement].to_s

      def add(requirement)
        if requirement.nil?
          Rails.logger.warn(LogLine.t('controllers.admin.demo.cards.uncatalogued', requirement: requirement_uuid))

          return redirect_to(demo_path(:documents))
        end

        card = ::Demo::Card.add(journey_id: journey.id, requirement:)
        return back_to_the_card unless fragment_asked?

        render_card(card)
      end

      def fragment_asked? = params[:fragment].present?

      def render_card(card)
        mark_as_fragment

        render partial: 'admin/demo/documents/card', locals: {
          procedure: journey.procedure_code,
          card: request_card(requirement_uuid: card.requirement_uuid, requirement_id: card.requirement_id, added: true),
        }
      end

      def mark_as_fragment = response.set_header('Deferred-Fragment', '1')

      def carried? = ::Demo::Card.exists?(journey_id: journey.id, requirement_uuid:)

      def report_unreachable_catalogue(error)
        Rails.logger.warn(LogLine.t('controllers.admin.demo.catalogue_unreachable', error: error.message))

        redirect_to demo_path(:documents)
      end

      def back_to_the_card = redirect_to(demo_path(:documents, anchor: "exigence-#{requirement_uuid}"))
    end
  end
end
