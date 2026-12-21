# Whoever opens the service provider's space through ProConnect: known by the
# address and the SIRET ProConnect returns, and admitted only where a
# registration carries that SIRET and names that address. Both are read again
# at every call, so that the team withdrawing the agent or the registration
# closes the space at the agent's next page.
ProviderAgent = Data.define(:email, :siret) do
  # The agent the entry without ProConnect opens the space as, in development
  # and test, under a SIRET no other fixture registers: `db/seeds.rb` registers
  # it and names the agent, and a run of the end-to-end suite on the same
  # database leaves it alone.
  def self.demonstration = new(email: 'agent.demonstration@fournisseur-exemple.gouv.fr', siret: '00000000000007')

  def domain = Agent.new(email:).domain

  def registration = RequesterRegistration.includes(:procedures).find_by(siret:)
end
