require 'rails_helper'

RSpec.describe 'The loader of the request card' do
  # Pinned: a portal writes these digests in `integrity`, and a file that
  # changed under the same address would be refused by every browser (OOTS-351 RG3).
  # A change to either file is a new version, with digests of its own.
  it 'keeps the digests portals pin the script and its stylesheet by (OOTS-351 RG3)' do
    { 'js' => 'sha384-HKxoqtW28OVW/bf8kQoMcu4D4zAhgDU8N83TxFl1HSnCOIvzAWmAY/QnRJIIQx22',
      'css' => 'sha384-vQTpswS57npNzxVmhcUJH4i/1BkXhKD95qZl1OpsNYqz71mKebiPDWA2fY3PJEIP' }.each do |extension, digest|
      get card_loader_path(version: 'v1.0.8', extension:)

      expect("sha384-#{Digest::SHA384.base64digest(response.body)}").to eq(digest)
    end
  end

  it 'carries the two attributes of the demonstration (OOTS-395 RG15)' do
    get card_loader_path(version: 'v1.0.8', extension: 'js')

    expect(response.body).to include("query.set('specification'", "query.set('requirementOutsideProcedure'")
  end

  it 'is readable from any origin, and kept for ever' do
    get card_loader_path(version: 'v1.0.8', extension: 'js')

    expect(response.headers).to include('Access-Control-Allow-Origin' => '*', 'Content-Type' => start_with('text/javascript'))
    expect(response.headers['Cache-Control']).to include('immutable')
  end

  it 'serves its stylesheet as one' do
    get card_loader_path(version: 'v1.0.8', extension: 'css')

    expect(response.headers['Content-Type']).to start_with('text/css')
    expect(response.body).to include('oots-request-card:not(:defined)')
  end

  it 'serves no version it does not know' do
    get '/card/v9.9.9/loader.js'

    expect(response).to have_http_status(:not_found)
  end

  # OOTS-414 RG12: the versions that call the card under its French address are
  # no longer served.
  it 'serves none of the versions before the English names' do
    %w[/carte/v1.0.6/chargeur.js /carte/v1.0.7/chargeur.js /card/v1.0.7/loader.js].each do |address|
      get address

      expect(response).to have_http_status(:not_found)
    end
  end
end
