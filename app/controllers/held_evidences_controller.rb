# Where a French service provider withdraws the evidence France holds for it —
# it declared no delivery address, or the one it declared refused the delivery:
# `GET /api/v1/demandes/:exchange_id/document`, under its call token.
#
# Under a token narrowed to no exchange, the one its server keeps: the token a
# card presents in the user's browser names its exchange, and the evidence is
# not to be handed to a browser. One that names an exchange finds none here.
#
# No `Oots-Signature`, unlike the evidence pushed: the provider fetches the
# bytes from this deployment's address over TLS, under a token it signs, where
# the push is a call it receives from whoever claims to be France.
class HeldEvidencesController < ActionController::API
  include RendersContractRefusals
  include ReadsUnderCallToken

  before_action :check_feature_flag
  before_action :authenticate_caller

  def show
    exchange = withdrawable_exchange
    return refuse_unknown_exchange if exchange.nil?

    result = EvidenceRequest::Withdraw.call(exchange:)
    return render_refusal(result.error[:key], result.error[:errors].join(' ; ')) unless result.success?

    hand_over(result.evidence)
  end

  private

  # Personal data, which no cache keeps.
  def hand_over(evidence)
    response.headers['Cache-Control'] = 'no-store'
    send_data evidence.content, type: evidence.mime_type, disposition: :inline
  end

  def withdrawable_exchange
    called_exchange if @call.exchange_id.nil?
  end

  def refused_request = { requester_id: @requester&.id, procedure_code: nil, country_code: nil }
end
