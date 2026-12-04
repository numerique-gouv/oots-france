require 'rails_helper'

# The test environment admits every host, so the check production applies is
# played here on the application wrapped as config/environments/production.rb
# wraps it.
RSpec.describe 'The hosts production admits' do
  let(:application) do
    ActionDispatch::HostAuthorization.new(Rails.application, [->(host) { Settings.permitted_host?(host) }],
      exclude: ->(request) { request.path == '/up' })
  end
  let(:requesters) { { '00000000000003' => { 'nom' => 'Démarche', 'url' => 'http://demarche.example/demo' } } }

  def request(method, path, host)
    Rack::MockRequest.new(application).request(method, path, 'HTTP_HOST' => host)
  end

  around do |example|
    with_environment('URL_OOTS_FRANCE' => 'https://oots.example', 'DONNEES_REQUETEURS' => requesters.to_json) do
      example.run
    end
  end

  it 'refuses a host it does not know' do
    expect(request('GET', '/', 'autre.example').status).to eq(403)
  end

  it 'serves the host of URL_OOTS_FRANCE and that of a requester' do
    expect(request('GET', '/', 'oots.example').status).to eq(200)
    expect(request('GET', '/', 'demarche.example:3000').status).to eq(200)
  end

  it 'lets the gateway notify under the docker service name' do
    expect(request('POST', '/domibus/notifications', 'web:3000').status).not_to eq(403)
  end

  it 'answers the health check under any host' do
    expect(request('GET', '/up', 'localhost:3000').status).to eq(200)
  end
end
