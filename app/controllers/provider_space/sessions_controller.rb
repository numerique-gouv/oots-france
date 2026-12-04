module ProviderSpace
  # The ProConnect button of the space, and its sign-out: the console's, on the
  # space's entrance, which asks ProConnect for the SIRET as well.
  class SessionsController < BaseController
    # The `state` and the `nonce` are kept in the session, which is what ties
    # the return to this departure.
    def create
      instance = Settings.proconnect_instance
      return redirect_to(provider_space_root_path) if instance.nil?

      result = LogLine.speaking { Admin::StartProConnectSignIn.call(instance:, entrance: pro_connect_entrance) }
      return pro_connect_failed(result.error[:errors]) unless result.success?

      depart(result)
    end

    def destroy
      id_token = take_id_token

      reset_session

      pro_connect = end_of_pro_connect_session(id_token)
      return redirect_to(pro_connect, allow_other_host: true) if pro_connect

      redirect_to provider_space_root_path, notice: :'admin.sessions.signed_out'
    end

    private

    def depart(result)
      session[pro_connect_entrance.departure_key] = { 'state' => result.state, 'nonce' => result.nonce }
      redirect_to result.authorization_url, allow_other_host: true
    end
  end
end
