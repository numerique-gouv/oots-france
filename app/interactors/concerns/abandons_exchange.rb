# What settles an exchange in failure when France can carry it no further: the
# families that do it, what each is called, and the sentence written on the
# exchange. Whether the failure then goes on is the caller's to decide. Shared by the two paths where no caller is
# waiting for an answer — a message arriving, and the deferred answer of a
# preview.
module AbandonsExchange
  REASONS = {
    UnreadableMessageError => :unreadable,
    # Never retried: what was received has been consumed already.
    Faraday::Error => :exchange_failed,
    # `EbmsError` drives a 422 back to the caller at fault, and no caller is on
    # these paths to receive it. One subclass does reach here all the same:
    # `SettleExchange` asks the directory where to hand the evidence over, and
    # `EvidenceRequesterNotFound` is raised there whenever the directory no
    # longer holds the requester of the exchange. What is too wide is the
    # family caught for that one subclass. Stub, tracked as OOTS-110.
    EbmsError => :exchange_impossible,
    # The worker refuses to start on a configuration it cannot satisfy, so this
    # is what is left: a variable that fails only when the path that reads it
    # is taken.
    ConfigurationError => :invalid_configuration,
  }.freeze

  FAMILIES = REASONS.keys.freeze

  private

  def abandon_exchange(exchange, error)
    return if exchange.nil? || exchange.settled?

    reason = REASONS.find { |family, _| error.is_a?(family) }.last
    exchange.failed!(code: nil, description: I18n.t('interactors.abandons_exchange.abandoned',
      reason: I18n.t("interactors.abandons_exchange.#{reason}"), error: error.message))
  end
end
