module ProviderSpace
  # The one page of the space, which says where the agent stands: not signed in,
  # their SIRET registered by nobody, not named on the registration that carries
  # it, or named — and then the registration, to amend. Nothing in the address
  # names a registration: the session's SIRET alone says which.
  class ConnectionsController < BaseController
    before_action :admit_named_agent

    def show; end

    def update
      return render(:show, status: :unprocessable_content) unless @registration.amend(**amendment)

      redirect_to provider_space_root_path, notice: :'provider_space.connections.update.saved'
    end

    private

    # Each state but the last renders here and stops: the form is shown, and
    # accepted, to a named agent alone.
    def admit_named_agent
      return render_sign_in unless provider_agent

      @registration = provider_agent.registration
      return render(:unregistered, status: :forbidden) unless @registration
      return render(:unnamed, status: :forbidden) unless @registration.names?(provider_agent.email)

      @procedure_names = CodeListClient.new.procedure_names(lang: I18n.locale)
    end

    def render_sign_in
      @pro_connect = Settings.proconnect_instance
      @development_agent = ProviderAgent.demonstration if Rails.env.local?

      render :sign_in
    end

    # One origin per line, as the field asks; an exemption only where its box is
    # ticked, with whatever basis was typed, so that a basis left empty is
    # refused rather than taken for no exemption.
    def amendment
      { origins: params[:origins].to_s.split(/\r?\n/).map(&:strip).compact_blank,
        jwks_url: params[:jwks_url].to_s.strip, delivery_url: params[:delivery_url].to_s.strip,
        exemptions: exemptions }
    end

    def exemptions
      declared = params[:exemptions]
      return {} unless declared.is_a?(ActionController::Parameters)

      declared.each_pair.with_object({}) do |(code, exemption), exempted|
        next unless exemption.is_a?(ActionController::Parameters) && exemption[:exempted] == '1'

        exempted[code.to_s] = exemption[:basis].to_s.strip
      end
    end
  end
end
