module Admin
  # The two addresses the deployment declares to ProConnect. Both answer
  # without a session — the agent is coming back to open or close one — and
  # both redirect rather than render: an authorization code is single use, and
  # leaving in the history a page that carries one invites replaying it.
  class ProConnectController < BaseController
    include ProConnectSession

    skip_before_action :require_administrator

    def login_callback
      instance = Settings.proconnect_instance
      return pro_connect_failed([LogLine.t('controllers.admin.pro_connect.undeclared')]) if instance.nil?

      result = LogLine.speaking { CompleteProConnectSignIn.call(instance:, **returned) }
      return admit(result) if result.success?
      return turn_away(result.error) if result.error[:key] == :agent_refused

      pro_connect_failed(result.error[:errors])
    end

    # Both sessions are closed whatever happens here: the Rails one before the
    # browser left, the ProConnect one by the time it comes back. What is left
    # to decide is the page it lands on.
    def logout_callback
      expected = session.delete(pro_connect_entrance.logout_key).to_h
      return signed_out_unacknowledged unless logout_state?(expected)
      return redirect_to(expected['france_connect'], allow_other_host: true) if expected['france_connect']

      return show_refusal(expected['refused_email']) if expected['refused_email']

      redirect_to new_admin_session_path, notice: :'admin.sessions.signed_out'
    end

    def admin_section? = false

    private

    # Read before `reset_session`, which takes the destination with the rest of
    # the session — what makes it serve only once. A new session identifier, so
    # that one an attacker managed to plant before the sign-in does not become
    # an authenticated one.
    def admit(result)
      destination = requested_path

      reset_session
      session[:agent_email] = result.agent.email
      keep_id_token(result.id_token)

      redirect_to destination || admin_root_path
    end

    # An address neither in an admitted domain nor invited opens nothing, and
    # its ProConnect session is ended so that the agent can come back with another one.
    def turn_away(error)
      domain = error[:domain] || LogLine.t('controllers.absent_domain')
      Rails.logger.warn(LogLine.t('controllers.admin.pro_connect.agent_refused', domain:))
      reset_session

      pro_connect = end_of_pro_connect_session(error[:id_token], refused_email: error[:email])
      return redirect_to(pro_connect, allow_other_host: true) if pro_connect

      show_refusal(error[:email])
    end

    def show_refusal(email)
      session[:pro_connect_refused_email] = email

      redirect_to new_admin_session_path
    end

    def signed_out_unacknowledged
      Rails.logger.warn(LogLine.t('controllers.admin.pro_connect.unexpected_logout_state'))

      redirect_to new_admin_session_path, notice: :'admin.sessions.signed_out'
    end
  end
end
