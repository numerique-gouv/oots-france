# Chapter 1 §4.2: « Any evidences that are returned in response are made available to the
# specific procedure end-user that issued the query for those evidences. »
class HeldEvidencesController < ActionController::API
  include ReadsUnderCallToken

  before_action :check_feature_flag
  before_action :authenticate_caller

  def show
    exchange = called_exchange
    return refuse_unknown_exchange if exchange.nil?

    result = EvidenceRequest::Withdraw.call(exchange:, by_requester: @call.exchange_id.nil?)
    return render_refusal(result.error[:key], result.error[:errors].join(' ; ')) unless result.success?

    hand_over(result.evidence)
  end

  private

  # Personal data, which no cache keeps.
  def hand_over(evidence)
    response.headers['Cache-Control'] = 'no-store'
    send_data evidence.content, type: evidence.mime_type, disposition: :inline
  end
end
