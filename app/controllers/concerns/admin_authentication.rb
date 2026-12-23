# GoodJob's dashboard is a mounted engine, which no filter of this application reaches:
# `config/initializers/good_job.rb` includes this module there through the load hook the gem
# offers for it.
module AdminAuthentication
  extend ActiveSupport::Concern

  include RecognisesAdministrator

  included do
    before_action :require_administrator
  end

  private

  def require_administrator
    return if administrator_signed_in?

    # Derived from the request and never from a parameter, so that the login page cannot be turned
    # into an open redirect. Only a GET: replaying the address of an action as a GET reaches a
    # route that does not exist, and GoodJob's retry and discard buttons are PUT.
    session[:requested_path] = request.fullpath if request.get?

    # A key and not a message: GoodJob's dashboard forces `:en` for the length of its actions,
    # whatever language the reader chose, and the login page translates the key.
    #
    # Named through the application's own helpers, because an isolated engine's controller is not
    # given them. `:see_other`, because GoodJob submits its retry and discard buttons through
    # Turbo, which ignores a redirect that is not a 303 on anything but a GET.
    redirect_to Rails.application.routes.url_helpers.new_admin_session_path,
      alert: :'admin.sessions.connection_required', status: :see_other
  end

  # Redirected rather than rendered in place: the jobs dashboard renders under `:en`, whatever
  # language the reader chose.
  def require_named_administrator
    return if named_administrator?

    redirect_to Rails.application.routes.url_helpers.admin_restricted_access_path, status: :see_other
  end

  def requested_path = session[:requested_path]
end
