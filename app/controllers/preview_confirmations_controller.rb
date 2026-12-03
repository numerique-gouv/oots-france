# The second call of the requester contract: the French service provider,
# having read on `GET /api/v1/demandes/:exchange_id` that a correspondent asks for a
# preview, confirms it — under a fresh token, which names the beneficiary again
# since the exchange never kept it, with the answers to the questions of the
# Data Service Directory the first request carried, which it kept without their
# values, and the address of its own page where the user is to be brought back.
# France then emits the second request of chapter 4.9 §2 step 12 and answers
# with the link to present to the user, whose visit runs in parallel.
#
# `ActionController::API` and not `ApplicationController`: the caller is a
# server, with no session and no cookie, and therefore no CSRF protection to
# disable.
class PreviewConfirmationsController < ActionController::API
  include RendersContractRefusals

  before_action :check_feature_flag
  before_action :authenticate
  before_action :find_exchange
  before_action :check_awaited
  before_action :check_resume_location
  before_action :check_provider_classifications

  def create
    result = EvidenceRequest::ConfirmPreview.call(
      exchange: @exchange,
      requester: @requester,
      beneficiary: @beneficiary,
      resume_location: confirmation[:adresseRetour],
      provider_classification_answers: answers,
      audit_trail:,
    )

    return refuse_failure(result) unless result.success?

    render json: ExchangeState.new(result.exchange, preview_link: result.preview_link).to_h, status: :accepted
  end

  private

  def confirmation = @confirmation ||= params.permit(:adresseRetour, classificationFournisseur: {})

  def answers = confirmation[:classificationFournisseur].to_h

  def answers_are_texts?
    asked = params[:classificationFournisseur]
    asked.nil? || (asked.is_a?(ActionController::Parameters) && answers.values.all?(String))
  end

  # Only an exchange France asked for, and for the requester that opened it:
  # one it answers has its own preview, and another requester's is as unknown
  # to this caller as one that never existed.
  def find_exchange
    @exchange = Exchange.find_by(exchange_id: params[:exchange_id], incoming: false, evidence_requester_id: @requester.id)
    return unless @exchange.nil?

    refuse(:unknown_exchange, I18n.t('evidence_requests.unknown'))
  end

  # Asked before anything is sent, and asked again under the lock of
  # `ConfirmExchange`, which alone settles two confirmations racing.
  def check_awaited
    refuse_with(:preview_not_awaited) unless @exchange.preview_required?
  end

  # The second request repeats the slot `EvidenceProviderClassification` of the
  # first — chapter 4.9 §2 step 12 —, whose values the exchange did not keep: an
  # answer to each question the first one carried, given again like the subject.
  def check_provider_classifications
    return refuse(:provider_classification_invalid, I18n.t('evidence_requests.provider_classification_invalid'), exchange: @exchange) unless answers_are_texts?
    return if EvidenceProviderClassification.all_answered?(@exchange.request_basis&.provider_classifications.to_a, answers)

    refuse_with(:provider_classifications_incomplete)
  end

  # Where the user is brought back to must be somewhere a browser can go.
  def check_resume_location
    return if WebAddress.new(confirmation[:adresseRetour]).openable?

    refuse_with(:resume_location_invalid)
  end

  def refuse_with(key) = refuse(key, I18n.t("preview_confirmations.create.#{key}"), exchange: @exchange)

  def refused_request
    { requester_id: @requester&.id, procedure_code: @exchange&.procedure_code, country_code: @exchange&.country_code }
  end
end
