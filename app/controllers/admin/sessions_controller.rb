module Admin
  # Inherits the guard and exempts two actions rather than sidestepping `Admin::BaseController`:
  # an action added here later is guarded unless someone says otherwise.
  class SessionsController < BaseController
    include ProConnectSession
    include EndsFranceConnectSession

    skip_before_action :require_administrator, only: %i[new create]

    def new
      @pro_connect = Settings.proconnect_instance
      @domains = Settings.proconnect_agent_domains
      @refused_email = session.delete(:pro_connect_refused_email)
      @development_agent = Agent.demonstration.email if Rails.env.local?
    end

    def create
      instance = Settings.proconnect_instance
      return redirect_to(new_admin_session_path) if instance.nil?

      result = LogLine.speaking { StartProConnectSignIn.call(instance:) }
      return pro_connect_failed(result.error[:errors]) unless result.success?

      depart(result)
    end

    # The identity is read before `reset_session` empties the session and the identity cookies.
    def destroy
      identity = demo_identity(::Demo::Entrance::CONSOLE)
      id_token = take_id_token

      reset_session

      france_connect = end_of_france_connect_session(identity)
      pro_connect = end_of_pro_connect_session(id_token, france_connect:)
      return redirect_to(pro_connect, allow_other_host: true) if pro_connect

      redirect_to france_connect || new_admin_session_path, allow_other_host: true,
        notice: :'admin.sessions.signed_out'
    end

    def admin_section? = false
  end
end
