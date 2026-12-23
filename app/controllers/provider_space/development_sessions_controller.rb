module ProviderSpace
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
