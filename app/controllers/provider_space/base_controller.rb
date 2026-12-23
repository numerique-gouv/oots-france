module ProviderSpace
  class BaseController < ApplicationController
    include ChosenLanguage
    include ProConnectSession

    helper_method :provider_agent

    def provider_space_page? = true

    private

    def provider_agent
      return @provider_agent if defined?(@provider_agent)

      stored = session[:provider_agent]
      @provider_agent = (ProviderAgent.new(email: stored['email'], siret: stored['siret']) if stored.is_a?(Hash))
    end

    # A new session identifier, so that one planted before the sign-in does not
    # become an authenticated one.
    def open_space(agent, destination = provider_space_root_path)
      reset_session
      session[:provider_agent] = { 'email' => agent.email, 'siret' => agent.siret }

      redirect_to destination
    end

    def pro_connect_entrance = ProConnectEntrance::PROVIDER_SPACE
  end
end
