module Admin
  module CommonServices
    class ConnectivityTestsController < BaseController
      include ReadsPmodeParties

      before_action :require_named_administrator

      def create
        ConnectivityTesting::RequestTests.call(parties: pmode_parties, party: params[:party])

        return render_blocks(access_point_rows) if params[:fragment].present?

        redirect_to admin_common_services_access_points_path, status: :see_other
      end
    end
  end
end
