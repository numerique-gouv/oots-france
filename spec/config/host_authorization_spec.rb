require 'rails_helper'

# The test environment admits every host, so the check production applies is
# played here on the application wrapped as config/environments/production.rb
# wraps it.
RSpec.describe 'The hosts production admits' do
  let(:application) do
    ActionDispatch::HostAuthorization.new(Rails.application, [->(host) { Settings.permitted_host?(host) }],
      exclude: ->(request) { request.path == '/up' })
  end

  def request(method, path, host)
    Rack::MockRequest.new(application).request(method, path, 'HTTP_HOST' => host)
  end

  around do |example|
    with_environment('OOTS_FRANCE_URL' => 'https://oots.example') do
      example.run
    end
  end

  it 'refuses a host it does not know' do
    expect(request('GET', '/', 'autre.example').status).to eq(403)
  end

  it 'serves the host of OOTS_FRANCE_URL' do
    expect(request('GET', '/', 'oots.example').status).to eq(200)
  end

  it 'lets the gateway notify under the docker service name' do
    expect(request('POST', '/domibus/notifications', 'web:3000').status).not_to eq(403)
  end

  it 'answers the health check under any host' do
    expect(request('GET', '/up', 'localhost:3000').status).to eq(200)
  end
end
