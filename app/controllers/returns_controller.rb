# The return address France puts in the second request of a preview (chapter 4.9 §5): confirming
# that it is the right user and resuming the procedure are the portal's duties, the portal holding
# the session.
class ReturnsController < ActionController::API
  include ActionController::Cookies
  include ChosenLanguage

  def show
    exchange = Exchange.find_by(return_token: params.expect(:token), incoming: false)

    return refuse(:unknown, :not_found) unless exchange&.preview_confirmed? && !exchange.pending?
    return refuse(:expired, :gone) unless exchange.return_open?

    returned = EvidenceRequest::ReturnToProcedure.call(exchange:, location: request.original_url)
    redirect_to returned.resume_address, allow_other_host: true, status: :see_other
  end

  private

  def refuse(key, status) = render(plain: I18n.t("returns.show.#{key}"), status:)
end
