module Admin
  module Demo
    # A card the operator adds to the documents page, beyond those the Evidence
    # Broker lists for the procedure of the journey, and takes off it again.
    #
    # Adding writes a row of `Demo::Card` under the journey, carrying the
    # requirement the catalogue names, and nothing else: the page resolves the
    # card from it, and asks for nothing until its button is clicked. Taking it
    # off deletes that row and nothing else — a request it opened goes on, in
    # `demo_requests` and in the exchange log, and a card of the same
    # requirement added again follows it.
    #
    # `::Demo::` and not `Demo::`: this file lives in `Admin::Demo`, which would
    # otherwise answer for the name.
    class CardsController < Admin::BaseController
      include HoldsDemoJourney

      # The form was rendered while the catalogue answered, and the click may
      # land after it stopped: back to the page, which then offers no choice to
      # add, the log keeping why.
      rescue_from CommonServicesError, with: :report_unreachable_catalogue

      # A submission that chose nothing adds nothing, and the page comes back as
      # it was; one resubmitted lands on the card it already added. A value that
      # is no UUID comes from no form this application renders.
      def create
        return redirect_to(demo_path(:documents)) if requirement_uuid.blank?
        return head :unprocessable_content unless requirement_uuid.match?(SemanticRepositoryAsset::UUID)
        return back_to_the_card if carried?

        add(Directories::Catalogue.new.requirement(requirement_uuid))
      rescue ActiveRecord::RecordNotUnique
        back_to_the_card
      end

      # Only a card the operator added: those the Evidence Broker lists for the
      # procedure are what the page shows it for. Asked by the page's script,
      # nothing but the header: the page holds the row of the requirement
      # already, hidden, and shows it again.
      def destroy
        ::Demo::Card.added(journey.id).where(requirement_uuid:).delete_all
        return redirect_to(demo_path(:documents)) unless fragment_asked?

        mark_as_fragment
        head :no_content
      end

      private

      def requirement_uuid = params[:requirement].to_s

      # Read in the catalogue the page offered it from, so that the row names
      # the requirement as the Evidence Broker does. One the catalogue no
      # longer holds — it changed since the page was rendered — adds nothing,
      # and the log says why.
      def add(requirement)
        if requirement.nil?
          Rails.logger.warn(LogLine.t('controllers.admin.demo.cards.uncatalogued', requirement: requirement_uuid))

          return redirect_to(demo_path(:documents))
        end

        card = ::Demo::Card.add(journey_id: journey.id, requirement:)
        return back_to_the_card unless fragment_asked?

        render_card(card)
      end

      # Asked by `demo_cards_controller.js`, which splices into the page what
      # changed rather than reloading it: every card there would otherwise
      # rebuild its frame and ask its exchanges again.
      def fragment_asked? = params[:fragment].present?

      def render_card(card)
        mark_as_fragment

        render partial: 'admin/demo/documents/card', locals: {
          procedure: journey.procedure_code,
          card: request_card(requirement_uuid: card.requirement_uuid, requirement_id: card.requirement_id, added: true),
        }
      end

      # The header is what tells the script that the answer is ours to splice
      # in, as `deferred_controller.js` reads it.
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
