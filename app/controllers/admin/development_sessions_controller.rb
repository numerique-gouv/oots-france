module Admin
  # Opens the space without ProConnect: `create` for the button of the login
  # page, in development and test; `show` for a link that names the page to
  # open, in development alone.
  #
  # The session it opens is the one a sign-in through ProConnect opens, for
  # `Agent.demonstration`: nothing downstream can tell the two apart.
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
