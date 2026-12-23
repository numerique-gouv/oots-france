# Chapter 4.9 §2, steps 15-17. Redirects to the space once the check is done: an authorization
# code is single use, and a page carrying one invites replaying it.
class PreviewIdentificationsController < ApplicationController
  include PreviewSpaceLanguage
  include RecognisesPreviewIdentity
  include TiesReturnToDeparture

  def login_callback
    departure = preview_departure
    preview = PreviewSession.issued(token: departure[:token], version: departure[:version])
    return refuse_unknown_departure(departure[:token], :unknown_preview) if preview.nil?
    return refuse_unknown_departure(departure[:token], :another_state) unless tied_to?(departure)

    spend_preview_departure
    identified(preview, departure)
  end

  private

  def identified(preview, departure)
    identification = completed_identification(departure)
    return identification_unavailable(preview) if identification.unreachable

    check(preview, departure, identification)
    back_to_the_space(preview)
  end

  def back_to_the_space(preview)
    redirect_to preview_session_path(version: preview.specification.segment, token: preview.token), status: :see_other
  end

  def completed_identification(departure)
    Demo::CompleteIdentification.call(
      code: params[:code], state: params[:state], expected: departure,
      announced_error: params[:error], error_description: params[:error_description],
      redirect_uri: PublicAddress.preview_france_connect_sign_in
    )
  end

  def check(preview, departure, identification)
    verdict = EvidenceProvision::CheckPreviewIdentity.call(preview_session: preview, identification:,
      return_url: departure[:returnurl], return_method: departure[:returnmethod]).verdict
    remember_preview_verdict(preview.token, verdict) if verdict
  end

  # i18n-tasks-use t('controllers.preview_identifications.unknown_preview')
  # i18n-tasks-use t('controllers.preview_identifications.another_state')
  def refuse_unknown_departure(token, reason)
    Rails.logger.warn(LogLine.t("controllers.preview_identifications.#{reason}", token: token.presence || '-'))

    render plain: t('controllers.preview_identifications.unknown_departure'), status: :bad_request
  end
end
