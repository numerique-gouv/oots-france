require 'rails_helper'

RSpec.describe 'The loader of the request card' do
  # Pinned: a portal writes these digests in `integrity`, and a file that
  # changed under the same address would be refused by every browser (OOTS-351 RG3).
  # A change to either file is a new version, with digests of its own.
  it 'keeps the digests portals pin the script and its stylesheet by (OOTS-351 RG3)' do
    { 'js' => 'sha384-gBUe6cdDkTGPIPG7+O071CeEU150XVLuMz964zXWQ36ZXaX3bMOK/lXXIhazaMR6',
      'css' => 'sha384-SVjBQ969xrTN+vrpN61McbGRksGZrUX6tQREW1IqSOFS+9XflARtvRfidoY4xYJd' }.each do |extension, digest|
      get card_loader_path(version: 'v1.2.0', extension:)

      expect("sha384-#{Digest::SHA384.base64digest(response.body)}").to eq(digest)
    end
  end

  it 'carries the two attributes of the demonstration (OOTS-395 RG15)' do
    get card_loader_path(version: 'v1.2.0', extension: 'js')

    expect(response.body).to include("query.set('specification'", "query.set('requirementOutsideProcedure'")
  end

  it 'carries the country the portal opens the card on, apart from the one the user chooses (OOTS-493 RG1)' do
    get card_loader_path(version: 'v1.2.0', extension: 'js')

    expect(response.body).to include("query.set('defaultCountry', this.getAttribute('country'))")
  end

  it 'is readable from any origin, and kept for ever' do
    get card_loader_path(version: 'v1.2.0', extension: 'js')

    expect(response.headers).to include('Access-Control-Allow-Origin' => '*', 'Content-Type' => start_with('text/javascript'))
    expect(response.headers['Cache-Control']).to include('immutable')
  end

  it 'serves its stylesheet as one' do
    get card_loader_path(version: 'v1.2.0', extension: 'css')

    expect(response.headers['Content-Type']).to start_with('text/css')
    expect(response.body).to include('oots-request-card:not(:defined)')
  end

  # OOTS-499 RG3: the loader advises on every reason the guide names; it builds
  # that of `origin_not_registered` from the procedure and the origin.
  it 'advises in the console on every reason the guide names' do
    advice = Rails.root.join('app/javascript/card_loader/v1.2.0.js').read[/var ADVICE = \{(.*?)\n  \}/m, 1]

    expect(advice.scan(/^    (\w+):/).flatten).to match_array(DeveloperGuide::REASONS - %w[origin_not_registered])
  end

  it 'serves no version it does not know' do
    get '/card/v9.9.9/loader.js'

    expect(response).to have_http_status(:not_found)
  end

  it 'serves no version the registry does not list, whatever its address' do
    %w[/card/v1.1.0/loader.js /card/v1.1.0/loader.css /carte/v1.0.6/chargeur.js /carte/v1.0.7/chargeur.js
       /card/v1.0.7/loader.js /carte/v1.0.8/chargeur.js /card/v1.0.8/chargeur.js /card/v1.0.8/loader.js].each do |address|
      get address

      expect(response).to have_http_status(:not_found)
    end
  end
end
