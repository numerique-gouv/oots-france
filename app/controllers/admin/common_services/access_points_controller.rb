module Admin
  module CommonServices
    class AccessPointsController < BaseController
      include ReadsPmodeParties

      before_action :require_named_administrator

      def index
        @rows = access_point_rows

        render_blocks(@rows) if params[:fragment].present?
      end
    end
  end
end
