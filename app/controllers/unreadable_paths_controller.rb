# What answers an address of the requester contract whose path decodes to
# bytes that are not UTF-8: Rails refuses it before dispatching to the route's
# controller, and `UnreadableContractPath` hands it here.
class UnreadablePathsController < ActionController::API
  include RendersContractRefusals

  def show = refuse_unreadable_text
end
