require 'rails_helper'

RSpec.describe 'GET /api/v1/openapi.json' do
  # RG8, CA8: reading the description opens nothing.
  it 'serves the description without a session or a token, the querying shut' do
    allow(Settings).to receive(:evidence_request_enabled?).and_return(false)

    get '/api/v1/openapi.json'

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq('application/json')
    expect(response.parsed_body).to eq(ContractDescription.document)
  end
end
