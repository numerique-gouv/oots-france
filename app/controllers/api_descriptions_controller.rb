# `GET /api/v1/openapi.json`: the description of the requester contract, read
# without a token and whatever the feature flag says — reading it opens
# nothing. Hence no `RendersContractRefusals`, which carries both checks.
class ApiDescriptionsController < ActionController::API
  def show
    render json: ContractDescription.document
  end
end
