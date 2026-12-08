# The term of what the request card keeps of an exchange: `Card::Request::KEPT_FOR`
# after the request (OOTS-351, decision of 2026-12-04). Past it, a card reloaded
# on the exchange says its status alone.
class ForgetCardRequestsJob < ApplicationJob
  queue_as :default

  def perform = Card::Request.forgettable.delete_all
end
