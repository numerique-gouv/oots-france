# One of the two ways in through ProConnect: the operator console's, and the
# service provider's space. The flow is the same; what differs is here — the
# scopes each asks for, the two return addresses each declares to ProConnect,
# the page a failure lands on, and where each keeps its departure, its sign-out
# and its ID Token, so that one browser signing into both keeps them apart.
class ProConnectEntrance < Data.define(:name, :scopes, :route_prefix, :sign_in_page, :departure_key, :logout_key,
  :id_token_cookie)
  # The address, and nothing else: the console asks an agent for nothing more.
  # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/scope-claims
  CONSOLE = new(name: 'console', scopes: 'openid email', route_prefix: 'admin', sign_in_page: 'new_admin_session',
    departure_key: :pro_connect, logout_key: :pro_connect_logout, id_token_cookie: :pro_connect_id_token)

  # The SIRET as well, which ties the agent to a registration: « string, 14
  # chiffres sans espace », and open to every service provider integrated since
  # August 2024 without asking.
  # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/donnees_fournies
  PROVIDER_SPACE = new(name: 'provider_space', scopes: 'openid email siret', route_prefix: 'provider_space',
    sign_in_page: 'provider_space_root', departure_key: :provider_space_pro_connect,
    logout_key: :provider_space_pro_connect_logout, id_token_cookie: :provider_space_pro_connect_id_token)

  def sign_in_return_path = path("#{route_prefix}_pro_connect_retour_connexion")

  def sign_out_return_path = path("#{route_prefix}_pro_connect_retour_deconnexion")

  def sign_in_page_path = path(sign_in_page)

  private

  def path(route) = Rails.application.routes.url_helpers.public_send(:"#{route}_path")
end
