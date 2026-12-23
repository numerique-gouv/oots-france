module Admin
  module Demo
    # The identity is shown and never typed: chapter 2.2 §2 makes the portal answerable for the
    # identity in the request matching the one the eID means yielded. The card names the evidence
    # provider and the evidence type before any request, as requirement 27 of chapter 1 §2 asks.
    class DocumentsController < Admin::BaseController
      include HoldsDemoJourney

      content_security_policy do |policy|
        policy.script_src :self, ::Demo::CardOrigin.url
        policy.style_src :self, ::Demo::CardOrigin.url
        policy.frame_src ::Demo::CardOrigin.url
      end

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

      def procedure_wording(requirements)
        DemoProcedureWording.new(
          code:, requirements:, published_name: code_lists.procedure_names(lang: I18n.locale)[code],
          published_name_language: I18n.locale.to_s,
        )
      end

      def code = journey.procedure_code

      # The first of the Evidence Broker's two queries (chapter 3.2.4).
      def procedure_requirements
        DirectoryLookup::FetchRequirements.call(evidence_broker: EvidenceBrokerClient.new, procedure_code: code)
          .requirements || []
      end

      def code_lists = CodeListClient.new

      # The Evidence Broker's first query, asked with neither of its optional parameters
      # (chapter 3.2.4 §4.2).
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
