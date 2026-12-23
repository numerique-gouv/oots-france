module Admin
  class DevelopmentSessionsController < BaseController
    skip_before_action :require_administrator

    def show
      raise ActionController::RoutingError, 'Not Found' unless Rails.env.development?

      destination = DevelopmentDestination.new(params[:to], root: admin_root_path).path
      open_console(destination)
    end

    def create
      raise ActionController::RoutingError, 'Not Found' unless Rails.env.local?

      open_console(requested_path || admin_root_path)
    end

    private

    def open_console(destination)
      reset_session
      session[:agent_email] = Agent.demonstration.email

      redirect_to destination
    end
  end
end
