require 'rails_helper'
require 'rake'

RSpec.describe 'demo:register' do
  subject(:run) do
    task = Rake::Task['demo:register']
    task.reenable
    task.invoke
  end

  before(:context) { Rails.application.load_tasks unless Rake::Task.task_defined?('demo:register') }

  # Without TLS, under the service of the stack the worker delivers to.
  it 'registers the demonstration procedure under the addresses the worker reaches' do
    allow(Settings).to receive(:oots_france_url).and_return('http://localhost:3007')

    expect { run }.to output(%r{clés à http://web:3007/demo/auth/public_keys}).to_stdout
    expect(RequesterRegistration.where(siret: Demo::Entrance::ALL.map(&:requester_id))).to all(have_attributes(
      jwks_url: 'http://web:3007/demo/auth/public_keys', delivery_url: 'http://web:3007/demo/oots/document',
    ))
  end
end
