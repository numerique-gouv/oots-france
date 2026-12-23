module Admin
  module CommonServices
    class ProceduresController < BaseController
      def index
        @procedures = catalogue.procedures
      end

      def show
        @procedure = found!(catalogue.procedure(params[:code]))
      end

      def country = read_declarations
    end
  end
end
