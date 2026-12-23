module ProviderSpace
  class ConnectionsController < BaseController
    before_action :admit_named_agent

    def show; end

    def edit; end

    def update
      return render(:edit, status: :unprocessable_content) unless @registration.amend(**amendment)

      redirect_to provider_space_root_path, notice: :'provider_space.connections.update.saved'
    end

    private

    def admit_named_agent
      return render_sign_in unless provider_agent

      @registration = provider_agent.registration
      return turn_away_unregistered unless @registration
      return turn_away_unnamed unless @registration.names?(provider_agent.email)

      @procedure_names = CodeListClient.new.procedure_names(lang: I18n.locale)
    end

    def turn_away_unregistered
      turn_away(:unregistered, LogLine.t('controllers.provider_space.connections.unregistered', **logged_agent))
    end

    def turn_away_unnamed
      turn_away(:unnamed, LogLine.t('controllers.provider_space.connections.unnamed', **logged_agent))
    end

    # The log gets the SIRET ProConnect returned for the agent and the domain of their address,
    # never the address itself.
    def turn_away(standing, reason)
      Rails.logger.warn(reason)

      render standing, status: :forbidden
    end

    def logged_agent
      { siret: provider_agent.siret, domain: provider_agent.domain || LogLine.t('controllers.absent_domain') }
    end

    def render_sign_in
      @pro_connect = Settings.proconnect_instance
      @development_agent = ProviderAgent.demonstration if Rails.env.local?

      render :sign_in
    end

    # A procedure whose box is ticked carries whatever basis was typed, so that a basis left empty
    # is refused rather than taken for no exemption.
    def amendment
      { origins: params[:origins].to_s.split(/\r?\n/).compact_blank, jwks_url: params[:jwks_url].to_s.strip,
        delivery_url: params[:delivery_url].to_s, exemptions: }
    end

    def exemptions
      declared = params[:exemptions]
      return {} unless declared.is_a?(ActionController::Parameters)

      declared.each_pair.with_object({}) do |(code, exemption), carried|
        next unless exemption.is_a?(ActionController::Parameters)

        carried[code.to_s] = (exemption[:basis].to_s.strip if exemption[:exempted] == '1')
      end
    end
  end
end
