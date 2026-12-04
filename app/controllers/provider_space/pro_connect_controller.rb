module ProviderSpace
  # The two addresses the space declares to ProConnect, beside the console's.
  # Both redirect rather than render, for the reason
  # `Admin::ProConnectController` gives.
  class ProConnectController < BaseController
    def retour_connexion
      instance = Settings.proconnect_instance
      return pro_connect_failed([LogLine.t('controllers.admin.pro_connect.undeclared')]) if instance.nil?

      result = LogLine.speaking { CompleteProConnectSignIn.call(instance:, **returned) }
      return pro_connect_failed(result.error[:errors]) unless result.success?

      open_space(result.provider_agent)
      keep_id_token(result.id_token)
    end

    def retour_deconnexion
      expected = session.delete(pro_connect_entrance.logout_key).to_h
      Rails.logger.warn(LogLine.t('controllers.admin.pro_connect.unexpected_logout_state')) unless logout_state?(expected)

      redirect_to provider_space_root_path, notice: :'admin.sessions.signed_out'
    end

    private

    # The departure is read once: a second return with the same `state` meets
    # an empty session.
    def returned
      { expected: session.delete(pro_connect_entrance.departure_key), code: params[:code], state: params[:state],
        announced_error: params[:error], error_description: params[:error_description] }
    end

    def logout_state?(expected)
      expected['state'].present? && ActiveSupport::SecurityUtils.secure_compare(expected['state'], params[:state].to_s)
    end
  end
end
