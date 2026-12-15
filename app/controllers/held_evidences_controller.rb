# Where the evidence France holds for a French service provider is handed over:
# `GET /api/v1/evidence_requests/:exchange_id/document`, under a call token — the one
# its server keeps, narrowed to no exchange, or the one the portal seals for the
# user's request card, which reads that exchange alone. Chapter 1 §4.2: « Any
# evidences that are returned in response are made available to the specific
# procedure end-user that issued the query for those evidences. »
#
# No `Oots-Signature`, unlike the evidence pushed: the provider fetches the
# bytes from this deployment's address over TLS, under a token it signs, where
# the push is a call it receives from whoever claims to be France.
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
