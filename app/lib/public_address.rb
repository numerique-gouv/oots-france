module PublicAddress
  module_function

  # The *Return URL* of chapter 4.9 §5, as the second request carries it.
  def preview_return(token) = compose(:preview_return, token:)

  # France's preview space, under the segment of the line of the request it
  # settles; chapter 4.9 §4 leaves the path free.
  def preview_session(token, specification) = compose(:preview_session, version: specification.segment, token:)

  def demo_france_connect_sign_in = compose(:demo_franceconnect_login_callback)

  def demo_france_connect_sign_out = compose(:demo_franceconnect_logout_callback)

  def preview_france_connect_sign_in = compose(:preview_franceconnect_login_callback)

  def pro_connect_sign_in(entrance) = compose(entrance.sign_in_return_route)

  def pro_connect_sign_out(entrance) = compose(entrance.sign_out_return_route)

  def key_set = compose(:auth_public_keys)

  def demo_key_set(base) = compose(:demo_auth_public_keys, base:)

  # Under the base the caller gives: without TLS, the evidence is delivered by
  # the worker, for which the deployment's own address is not this one.
  def demo_registration(base) = { jwks_url: demo_key_set(base), delivery_url: compose(:demo_oots_document, base:) }

  def compose(route, base: Settings.oots_france_url, **params)
    "#{base}#{Rails.application.routes.url_helpers.public_send(:"#{route}_path", **params)}"
  end
  private_class_method :compose
end
