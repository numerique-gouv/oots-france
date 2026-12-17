module Admin
  module Demo
    # The page an exchange is asked for from: it carries the identity the
    # authentication attested — shown and never typed, chapter 2.2 §2 making the
    # portal answerable for the identity in the request matching the one the eID
    # means yielded — and one request card per requirement, placed by the
    # loader as a service provider's portal places it (OOTS-395 RG1). The card
    # names the evidence provider and the evidence type before any request —
    # requirement 27 of chapter 1 §2 — and does everything else through the
    # contract: this page knows of each card only its requirement and the
    # exchanges it opened (`::Demo::Request`).
    #
    # The requirements are read from the Evidence Broker, as the title of the
    # procedure is: a portal knows which requirements it is made of, and the
    # demonstration, generic on the procedures, learns them there.
    class DocumentsController < Admin::BaseController
      include HoldsDemoJourney

      # The card's origin beside the page's own, under the three directives a
      # portal opens to it (OOTS-395 RG2).
      content_security_policy do |policy|
        policy.script_src :self, ::Demo::CardOrigin.url
        policy.style_src :self, ::Demo::CardOrigin.url
        policy.frame_src ::Demo::CardOrigin.url
      end

      # A directory that cannot be reached leaves the page without its cards;
      # the operator reads what happened rather than a 500.
      rescue_from CommonServicesError, with: :report_unreachable_directories

      def show
        requirements = procedure_requirements
        @procedure = procedure_wording(requirements)
        listed = requirements.map { |requirement| card(requirement.uuid, requirement.id) }
        listed_uuids = listed.map(&:requirement_uuid)
        added = added_cards(listed_uuids)
        @cards = listed + added
        @addable = addable_requirements(listed_uuids, added.map(&:requirement_uuid))
      end

      private

      def card(requirement_uuid, requirement_id, added: false)
        request_card(requirement_uuid:, requirement_id:, added:)
      end

      def added_cards(listed)
        ::Demo::Card.added(journey.id).reject { |added| added.requirement_uuid.in?(listed) }
          .map { |added| card(added.requirement_uuid, added.requirement_id, added: true) }
      end

      # The heading the home page stands under, said again here: the two are one
      # journey, and the procedure is what it is about.
      def procedure_wording(requirements)
        DemoProcedureWording.new(
          code:, requirements:, published_name: code_lists.procedure_names(lang: I18n.locale)[code],
          published_name_language: I18n.locale.to_s,
        )
      end

      def code = journey.procedure_code

      # The first of the Evidence Broker's two queries (chapter 3.2.4), as the
      # home page asks it: a refusal lists nothing, an outage raises.
      def procedure_requirements
        DirectoryLookup::FetchRequirements.call(evidence_broker: EvidenceBrokerClient.new, procedure_code: code)
          .requirements || []
      end

      def code_lists = CodeListClient.new

      # Every requirement of the Evidence Broker's catalogue — its first query,
      # asked with neither of its optional parameters (chapter 3.2.4 §4.2) — less
      # those of the procedure, in the alphabetical order of their names. Those
      # of a card the operator added are carried, their rows hidden: taking the
      # card off shows its row again, without reading the catalogue a second
      # time. A catalogue that cannot be read costs this choice and nothing
      # else: the cards stand, and the log keeps why.
      def addable_requirements(listed, added)
        Directories::Catalogue.new.requirements
          .reject { |requirement| requirement.uuid.in?(listed) }
          .map { |requirement| DemoAddableRequirement.of(requirement, carried: requirement.uuid.in?(added)) }
          .sort_by { |addable| addable.name.downcase }
      rescue CommonServicesError => e
        Rails.logger.warn(LogLine.t('controllers.admin.demo.catalogue_unreachable', error: e.message))

        nil
      end

      def report_unreachable_directories(error)
        @unreachable = error.message
        @procedure = procedure_wording(nil)
        @cards = []

        render :show, status: :bad_gateway
      end
    end
  end
end
