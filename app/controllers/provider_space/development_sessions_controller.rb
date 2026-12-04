module ProviderSpace
  # Opens the space without ProConnect, in development and test only, as
  # `Admin::DevelopmentSessionsController` opens the console: the route is
  # drawn in those two environments alone, and this action refuses anywhere
  # else should it ever be reached. The session is the one a sign-in through
  # ProConnect opens, for `ProviderAgent.demonstration`.
  class DevelopmentSessionsController < BaseController
    def create
      raise ActionController::RoutingError, 'Not Found' unless Rails.env.local?

      open_space(ProviderAgent.demonstration)
    end
  end
end
