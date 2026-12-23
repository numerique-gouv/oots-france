class ForgetCardRequestsJob < ApplicationJob
  queue_as :default

  def perform = Card::Request.forgettable.delete_all
end
