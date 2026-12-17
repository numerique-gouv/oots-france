require 'spec_helper'
ENV['RAILS_ENV'] ||= 'test'
require_relative '../config/environment'
abort('The Rails environment is running in production mode!') if Rails.env.production?
require 'rspec/rails'
require 'webmock/rspec'
require 'state_machines-rspec'

Rails.root.glob('spec/support/**/*.rb').sort_by(&:to_s).each { |f| require f }

begin
  ActiveRecord::Migration.maintain_test_schema!
rescue ActiveRecord::PendingMigrationError => e
  abort e.to_s.strip
end

RSpec.configure do |config|
  # `spec/fixtures/` holds the reference XML messages, not ActiveRecord
  # fixtures: pointing `fixture_paths` at it would have Rails try to load
  # every envelope as a table. Test data comes from FactoryBot instead.
  config.use_transactional_fixtures = true
  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!

  config.include FactoryBot::Syntax::Methods
  config.include StateMachinesRspec::Matchers
  config.include Fixtures
  config.include LongNames
  config.include PreviewRequests
  config.include ReceivedRequests
  config.include Correlation
  config.include GatewayStubs
  config.include CodeListStubs
  config.include DirectoryStubs
  config.include DirectorySnapshots
  config.include RequesterTokens
  config.include DemoContractStubs
  config.include CardContractStubs
  config.include FranceConnectStubs
  config.include ProConnectStubs
  config.include ApiParticulierStubs
  config.include RenderedText
  config.include LcmResponses
  config.include FrenchDeclarationAnswers
end

Shoulda::Matchers.configure do |config|
  config.integrate do |with|
    with.test_framework :rspec
    with.library :rails
  end
end
