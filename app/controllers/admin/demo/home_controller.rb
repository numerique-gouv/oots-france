module Admin
  module Demo
    class HomeController < Admin::BaseController
      include ReadsDemoJourney

      rescue_from CommonServicesError, with: :stand_without_the_directories

      def show
        @specification = EdmSpecification.from_segment(params[:version])
        @france_connect_instances = Settings.france_connect_instances
        @wording = wording(requirements)
      end

      private

      def code = params[:procedure]

      # The first of the Evidence Broker's two queries (chapter 3.2.4).
      def requirements
        DirectoryLookup::FetchRequirements.call(
          evidence_broker: EvidenceBrokerClient.new, procedure_code: code,
        ).requirements
      end

      def wording(requirements)
        DemoProcedureWording.new(
          code:, requirements:, published_name: CodeListClient.new.procedure_names(lang: I18n.locale)[code],
          published_name_language: I18n.locale.to_s,
        )
      end

      def stand_without_the_directories(error)
        Rails.logger.warn(LogLine.t('controllers.admin.demo.home.no_requirements', error: error.message))

        @specification = EdmSpecification.from_segment(params[:version])
        @wording = wording(nil)

        render :show
      end
    end
  end
end
