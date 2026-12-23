class ApiDescriptionsController < ActionController::API
  def show
    render json: ContractDescription.document
  end
end
