require 'rails_helper'

RSpec.describe 'GET /api/docs' do
  def page = response.parsed_body

  it 'renders the description with Swagger UI, in French' do
    get '/api/docs'

    expect(response).to have_http_status(:ok)
    expect(page.at_css('html')['lang']).to eq('fr')
    expect(page.at_css('title').text).to eq(ContractDescription.title)
    expect(page.at_css('#swagger-ui')['data-description-url']).to eq('/api/v1/openapi.json')
  end

  # RG9, CA9: the page loads nothing of another origin.
  it 'loads its scripts and stylesheets from the application alone' do
    get '/api/docs'

    addresses = page.css('script[src], link[href]').map { it['src'] || it['href'] }

    expect(addresses).to be_present
    expect(addresses).to all(start_with('/'))
    expect(addresses).not_to include(start_with('//'))
  end

  # Without it, Swagger UI sends the description to validator.swagger.io.
  it 'mounts Swagger UI without its online validator' do
    script = Rails.root.join('app/javascript/api_documentation.js').read

    expect(script).to include('validatorUrl: null')
  end

  # RG10, CA10.
  it 'renders the same page to a reader who chose English' do
    get '/api/docs'
    french = response.body
    get root_path(locale: 'en')

    get '/api/docs'

    expect(response.body).to eq(french)
  end
end
