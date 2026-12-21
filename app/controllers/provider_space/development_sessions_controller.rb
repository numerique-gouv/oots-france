module ProviderSpace
  # Opens the space without ProConnect, as `Admin::DevelopmentSessionsController`
  # opens the console: `create` for the button of the sign-in page, in
  # development and test; `show` for a link that names the page to open, in
  # development alone. The session is the one a sign-in through ProConnect
  # opens, for `ProviderAgent.demonstration`.
  class DevelopmentSessionsController < BaseController
    def show
      raise ActionController::RoutingError, 'Not Found' unless Rails.env.development?

      destination = DevelopmentDestination.new(params[:to], root: provider_space_root_path).path
      open_space(ProviderAgent.demonstration, destination)
    end

    def create
      raise ActionController::RoutingError, 'Not Found' unless Rails.env.local?

      open_space(ProviderAgent.demonstration)
    end
  end
end
