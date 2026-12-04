require 'rails_helper'

RSpec.describe 'The loader of the request card' do
  # Pinned: a portal writes this digest in `integrity`, and a loader that
  # changed under the same address would be refused by every browser (RG3).
  # A change to the file is a new version, with a digest of its own.
  let(:digest) { 'sha384-qe+Q6RY60m4MqBuvV4iVEFzT6v4GqvqVCriIMoDDj5s/l0THW5X8n4MNSF21LXrC' }

  it 'keeps the digest portals pin it by (RG3)' do
    get card_loader_path(version: 'v1.0.0')

    expect("sha384-#{Digest::SHA384.base64digest(response.body)}").to eq(digest)
  end

  it 'is readable from any origin, and kept for ever' do
    get card_loader_path(version: 'v1.0.0')

    expect(response.headers).to include('Access-Control-Allow-Origin' => '*', 'Content-Type' => start_with('text/javascript'))
    expect(response.headers['Cache-Control']).to include('immutable')
  end

  it 'serves no version it does not know' do
    get '/carte/v9.9.9/chargeur.js'

    expect(response).to have_http_status(:not_found)
  end
end
