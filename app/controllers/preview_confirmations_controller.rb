# The second request of chapter 4.9 §2 step 12, under a fresh token, which names the beneficiary
# again since the exchange never kept it.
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
      resume_location: confirmation[:returnUrl],
      provider_classification_answers: answers,
      audit_trail:,
    )

    return refuse_failure(result) unless result.success?

    render json: ExchangeState.new(result.exchange, preview_link: result.preview_link).to_h, status: :accepted
  end

  private

  def confirmation = @confirmation ||= params.permit(:returnUrl, providerClassification: {})

  def answers = confirmation[:providerClassification].to_h

  def answers_are_texts?
    asked = params[:providerClassification]
    asked.nil? || (asked.is_a?(ActionController::Parameters) && answers.values.all?(String))
  end

  def find_exchange
    @exchange = Exchange.find_by(exchange_id: params[:exchange_id], incoming: false, evidence_requester_id: @requester.id)
    return unless @exchange.nil?

    refuse(:unknown_exchange, I18n.t('evidence_requests.unknown'))
  end

  # Asked again under the lock of `ConfirmExchange`, which alone settles two confirmations racing.
  def check_awaited
    refuse_with(:preview_not_awaited) unless @exchange.preview_required?
  end

  # The second request repeats the slot `EvidenceProviderClassification` of the first — chapter
  # 4.9 §2 step 12 —, whose values the exchange did not keep.
  def check_provider_classifications
    return refuse(:provider_classification_invalid, I18n.t('evidence_requests.provider_classification_invalid'), exchange: @exchange) unless answers_are_texts?
    return if EvidenceProviderClassification.all_answered?(@exchange.request_basis&.provider_classifications.to_a, answers)

    refuse_with(:provider_classifications_incomplete)
  end

  def check_resume_location
    return if WebAddress.new(confirmation[:returnUrl]).openable?

    refuse_with(:return_url_invalid)
  end

  def refuse_with(key) = refuse(key, I18n.t("preview_confirmations.create.#{key}"), exchange: @exchange)

  def refused_request
    { requester_id: @requester.id, procedure_code: @exchange&.procedure_code, country_code: @exchange&.country_code }
  end
end
