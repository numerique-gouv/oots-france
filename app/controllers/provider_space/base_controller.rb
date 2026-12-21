module ProviderSpace
  # The service provider's space, a page of the public site where an agent the
  # team named on a registration amends it. Its session is its own,
  # `session[:provider_agent]`, which the console's guard never reads; and it
  # never reads the console's `session[:agent_email]`. A sign-in here renews the
  # whole session, and so signs out of the console.
  class BaseController < ApplicationController
    include ChosenLanguage
    include ProConnectSession

    helper_method :provider_agent

    def provider_space_page? = true

    private

    # Read again at every request: the address and the SIRET are what the
    # sign-in established, and whether they open anything is decided page by
    # page from the registration.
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
