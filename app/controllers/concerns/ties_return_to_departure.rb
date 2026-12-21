# The `state` FranceConnect+ sends back with a code as with an error: a return
# carrying another — a forged link, a second tab's departure — is not this
# departure's, and must not consume it (RFC 6749 §10.12).
module TiesReturnToDeparture
  extend ActiveSupport::Concern

  private

  def tied_to?(departure)
    expected = departure.to_h.symbolize_keys[:state]
    expected.present? && ActiveSupport::SecurityUtils.secure_compare(expected.to_s, params[:state].to_s)
  end
end
