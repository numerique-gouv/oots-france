# What the login page and the two ProConnect returns share. The end of the
# agent's ProConnect session first, which both a sign-out and the refusal of an
# address outside the admitted domains go through: « Par défaut, ProConnect réutilisera une session existante », so a
# session left open would bring the same address back at the next click.
# https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/implementation_technique
#
# Each including controller serves one `ProConnectEntrance`, the console's
# unless it says otherwise, and keeps under that entrance's names what it
# writes: the console and the service provider's space never read each other's.
# Both renew the browser's whole session at a sign-in, so that signing into one
# signs out of the other.
#
# Called **after** `reset_session`: what the return needs is all the fresh
# session holds — the `state`, the end of the FranceConnect+ session to chain
# on, the address the refusal names.
module ProConnectSession
  extend ActiveSupport::Concern

  private

  # The `/session/end` address, or `nil` when there is no ProConnect session to
  # end or ProConnect cannot be reached: the agent is signed out here either
  # way, and ProConnect closes its own session after twelve hours.
  def end_of_pro_connect_session(id_token, france_connect: nil, refused_email: nil)
    instance = Settings.proconnect_instance
    return nil if instance.nil? || id_token.blank?

    result = LogLine.speaking { Admin::EndProConnectSession.call(instance:, id_token:, entrance: pro_connect_entrance) }
    return log_unended(result) unless result.success?

    session[pro_connect_entrance.logout_key] = { 'state' => result.state, 'france_connect' => france_connect,
                                                 'refused_email' => refused_email }.compact
    result.end_session_url
  end

  # The ID Token the sign-out hands back as `id_token_hint`, kept in a cookie
  # of its own and not in the session, the cookie store bounding each cookie at
  # four kibibytes, as `DemoIdentityCookie` says. Encrypted like the session, and as unreadable to a
  # script; `reset_session` does not reach it, so it is taken explicitly.
  # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/implementation_technique
  def keep_id_token(id_token)
    cookies.encrypted[pro_connect_entrance.id_token_cookie] = { value: id_token, httponly: true, same_site: :lax }
  end

  def take_id_token
    cookie = pro_connect_entrance.id_token_cookie

    cookies.encrypted[cookie].tap { cookies.delete(cookie) }
  end

  # What went wrong goes to the log, for the operator alone; the page says one
  # sentence for every cause.
  def pro_connect_failed(reasons)
    Rails.logger.warn(reasons.join(' '))

    redirect_to public_send(:"#{pro_connect_entrance.sign_in_page}_path"), alert: :'admin.sessions.pro_connect_failed'
  end

  def pro_connect_entrance = ProConnectEntrance::CONSOLE

  # The `state` and the `nonce` are kept in the session, which is what ties
  # the return to this departure.
  def depart(result)
    session[pro_connect_entrance.departure_key] = { 'state' => result.state, 'nonce' => result.nonce }
    redirect_to result.authorization_url, allow_other_host: true
  end

  # The departure is read once: a second return with the same `state` meets
  # an empty session.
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
