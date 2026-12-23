class ApplicationController < ActionController::Base
  include DemoRoutes

  helper_method :admin_section?, :presentation_page?, :provider_space_page?

  def admin_section? = false

  def presentation_page? = false

  def provider_space_page? = false

  private

  # Lax lets a top-level navigation back from an identity provider carry it.
  def keep_encrypted(name, value)
    cookies.encrypted[name] = { value:, httponly: true, same_site: :lax }
  end

  # The cookies kept beside the session go with it: an identity, a departure or
  # a verdict outliving a sign-out or a new sign-in would carry one agent's walk
  # over to the next.
  def reset_session
    super
    (DemoIdentityCookie::COOKIES + RecognisesPreviewIdentity::COOKIES).each { |name| cookies.delete(name) }
  end
end
