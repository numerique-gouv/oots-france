# Rails refuses a path decoding to bytes that are not UTF-8 before dispatching to the route's
# controller, and `UnreadableContractPath` hands it here.
class UnreadablePathsController < ActionController::API
  include RendersContractRefusals

  def show = refuse_unreadable_text
end
