module RecognisesAdministrator
  extend ActiveSupport::Concern

  included do
    helper_method :signed_in_email, :named_administrator?
  end

  private

  # Admitted again at every request rather than once at the sign-in: a domain taken out of
  # `PROCONNECT_AGENT_DOMAINS`, or an invitation withdrawn, closes the sessions it had opened at
  # their next page.
  def administrator_signed_in?
    email = session[:agent_email]

    email.present? && Agent.new(email:).admitted?
  end

  # Read in the list at every request, so that naming or dismissing an agent takes effect at their
  # next page.
  def named_administrator?
    return @named_administrator if defined?(@named_administrator)

    @named_administrator = administrator_signed_in? && Administrator.appointed?(signed_in_email)
  end

  def signed_in_email = session[:agent_email]
end
