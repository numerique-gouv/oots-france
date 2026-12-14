require 'rails_helper'

RSpec.describe 'The loader of the request card' do
  # Pinned: a portal writes these digests in `integrity`, and a file that
  # changed under the same address would be refused by every browser (OOTS-351 RG3).
  # A change to either file is a new version, with digests of its own.
  let(:digests) do
    { 'js' => 'sha384-FZ++WY7RwsqXly71akmhnBu3uclAW2XMEPJX05x1lxk34YVKBOTcbOyo1n3s992h',
      'css' => 'sha384-fE+NHTlQE3W5Zyn34blsqW5ztEFsB2ccVyXcpiJc0ubF/Km1VFppNDEDmUuk8S5Q' }
  end

  it 'keeps the digests portals pin the script and its stylesheet by (OOTS-351 RG3)' do
    digests.each do |extension, digest|
      get card_loader_path(version: 'v1.0.6', extension:)

      expect("sha384-#{Digest::SHA384.base64digest(response.body)}").to eq(digest)
    end
  end

  it 'serves the version that carries the two attributes of the demonstration beside it (OOTS-395 RG15)' do
    get card_loader_path(version: 'v1.0.7', extension: 'js')

    expect(response.body).to include("query.set('specification'", "query.set('exigenceHorsDemarche'")
  end

  it 'keeps the digests of that version too' do
    { 'js' => 'sha384-dWMpQcybCTDi5OgWqfBxc+FqA9PvGfJBIEaU/Vc321A0e4ZO96qkh2j5V7FA9FC7',
      'css' => 'sha384-09PCaBNXDMAWxEVvucnO7wq3K2IYGvzH2nLCF3s9ckXPtCHUapZno1vtKgjOP0cm' }.each do |extension, digest|
      get card_loader_path(version: 'v1.0.7', extension:)

      expect("sha384-#{Digest::SHA384.base64digest(response.body)}").to eq(digest)
    end
  end

  it 'is readable from any origin, and kept for ever' do
    get card_loader_path(version: 'v1.0.6', extension: 'js')

    expect(response.headers).to include('Access-Control-Allow-Origin' => '*', 'Content-Type' => start_with('text/javascript'))
    expect(response.headers['Cache-Control']).to include('immutable')
  end

  it 'serves its stylesheet as one' do
    get card_loader_path(version: 'v1.0.6', extension: 'css')

    expect(response.headers['Content-Type']).to start_with('text/css')
    expect(response.body).to include('oots-justificatif:not(:defined)')
  end

  it 'serves no version it does not know' do
    get '/carte/v9.9.9/chargeur.js'

    expect(response).to have_http_status(:not_found)
  end
end
