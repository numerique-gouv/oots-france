# « Par défaut, ProConnect réutilisera une session existante », so a session left open would bring
# the same address back at the next click.
# https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/implementation_technique
#
# The console and the service provider's space never read each other's keys, and both renew the
# browser's whole session at a sign-in, so that signing into one signs out of the other.
#
# Called **after** `reset_session`: what the return needs is all the fresh session holds — the
# `state`, the end of the FranceConnect+ session to chain on, the address the refusal names.
module ProConnectSession
  extend ActiveSupport::Concern

  private

  # `nil` also when ProConnect cannot be reached: the agent is signed out here either way, and
  # ProConnect closes its own session after twelve hours.
  def end_of_pro_connect_session(id_token, france_connect: nil, refused_email: nil)
    instance = Settings.proconnect_instance
    return nil if instance.nil? || id_token.blank?

    result = LogLine.speaking { Admin::EndProConnectSession.call(instance:, id_token:, entrance: pro_connect_entrance) }
    return log_unended(result) unless result.success?

    session[pro_connect_entrance.logout_key] = { 'state' => result.state, 'france_connect' => france_connect,
                                                 'refused_email' => refused_email }.compact
    result.end_session_url
  end

  # Sent back at the sign-out as `id_token_hint`. A cookie of its own and not the session, the
  # cookie store bounding each cookie at four kibibytes; `reset_session` does not reach it, so it
  # is taken explicitly.
  # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/implementation_technique
  def keep_id_token(id_token)
    cookies.encrypted[pro_connect_entrance.id_token_cookie] = { value: id_token, httponly: true, same_site: :lax }
  end

  def take_id_token
    cookie = pro_connect_entrance.id_token_cookie

    cookies.encrypted[cookie].tap { cookies.delete(cookie) }
  end

  def pro_connect_failed(reasons)
    Rails.logger.warn(reasons.join(' '))

    redirect_to public_send(:"#{pro_connect_entrance.sign_in_page}_path"), alert: :'admin.sessions.pro_connect_failed'
  end

  def pro_connect_entrance = ProConnectEntrance::CONSOLE

  def depart(result)
    session[pro_connect_entrance.departure_key] = { 'state' => result.state, 'nonce' => result.nonce }
    redirect_to result.authorization_url, allow_other_host: true
  end

  # The departure is read once: a second return with the same `state` meets an empty session.
  def returned
    { expected: session.delete(pro_connect_entrance.departure_key), code: params[:code], state: params[:state],
      announced_error: params[:error], error_description: params[:error_description] }
  end

  def logout_state?(expected)
    expected['state'].present? && ActiveSupport::SecurityUtils.secure_compare(expected['state'], params[:state].to_s)
  end

  def log_unended(result)
    Rails.logger.warn(result.error[:errors].join(' '))

    nil
  end
end
