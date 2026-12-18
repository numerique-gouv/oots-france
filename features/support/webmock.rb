require 'webmock/cucumber'
# Cucumber loads `env.rb` first, then the other support files in reverse
# alphabetical order, and runs `After` hooks in reverse order of declaration:
# left to itself, `rspec_mocks.rb` would declare its teardown after the hook
# below, and run it first.
require_relative 'rspec_mocks'

# Nothing leaves the machine in the default profile, and what tries to leave
# fails the scenario, naming the address — the regime `spec/rails_helper.rb`
# applies. A
# scenario reaching a server of the Commission would otherwise depend on the
# network, and wait `CommonServicesQuery::TIMEOUT` on a host dropping packets.
Before('not @bout_en_bout') do
  WebMock.enable!
  WebMock.disable_net_connect!(allow_localhost: true)
end

# The end-to-end scenarios exist to cross the real central directories and the
# real gateway: WebMock is taken off their path entirely rather than told to let
# them through, so that nothing of it can stand between them and the network.
Before('@bout_en_bout') do
  WebMock.disable!
end

# A browser scenario can end while the application still serves one of its
# requests — a card reading again an exchange still pending —, which would then
# fail on doubles already taken off. Declared last, this hook waits for them
# before the teardown of the `allow` doubles, `WebMock.reset!` and the cleaning
# of the database.
After('@javascript') { Capybara.reset_sessions! }
