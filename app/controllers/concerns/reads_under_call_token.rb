# What a French service provider calls under its call token, rather than a
# beneficiary token: the state of an exchange it opened, and the evidence France
# holds for it. Neither names anybody, nor spends anything, so neither refusal
# is journalled — a reading is neither an exchange nor a request refused.
module ReadsUnderCallToken
  extend ActiveSupport::Concern

  private

  def authenticate_caller
    token = bearer_token
    return render_refusal(:invalid_token, I18n.t('controllers.renders_contract_refusals.token_missing')) if token.nil?

    opened = EvidenceRequest::OpenCallToken.call(token:)
    return render_refusal(opened.error[:key], printable(opened.error[:errors].join(' ; '))) unless opened.success?

    @requester = opened.requester
    @call = opened.call
  end

  # Only an exchange France asked for, and for the requester that opened it:
  # one it answers, or another requester's, is as unknown as one never opened —
  # and so is any exchange but the one a narrowed token names.
  def called_exchange
    exchange_id = params.expect(:exchange_id)
    return unless @call.admits?(exchange_id)

    Exchange.find_by(exchange_id:, incoming: false, evidence_requester_id: @requester.id)
  end

  def refuse_unknown_exchange = render_refusal(:unknown_exchange, I18n.t('evidence_requests.unknown'))
end
