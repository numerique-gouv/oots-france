module Admin
  module Demo
    # Every code a request may name in its `Procedure` slot (`R-EDM-REQ-C003`, FATAL), and nothing
    # else.
    class ProceduresController < Admin::BaseController
      include ReadsDemoJourney

      def index
        @specification = EdmSpecification.from_segment(params[:version])
        @requirements_declared = declared_by_france
        @procedures = ProcedureCode.ordered(declared: @requirements_declared.keys)
        @names = code_lists.procedure_names(lang: I18n.locale)
        @country_name = code_lists.country_names(lang: I18n.locale)[country]
      end

      private

      def declared_by_france
        Directories::Catalogue.new.procedures_in(country).to_h { |procedure| [procedure.code, procedure.requirements.size] }
      rescue CommonServicesError => e
        Rails.logger.warn(LogLine.t('controllers.admin.demo.procedures.undeclared', error: e.message))

        {}
      end

      def country = ::Declaration::COUNTRY

      def code_lists = @code_lists ||= CodeListClient.new
    end
  end
end
