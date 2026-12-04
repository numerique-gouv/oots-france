# Whoever opens the service provider's space through ProConnect: known by the
# address and the SIRET ProConnect returns, and admitted only where a
# registration carries that SIRET and names that address. Both are read again
# at every call, so that the team withdrawing the agent or the registration
# closes the space at the agent's next page.
ProviderAgent = Data.define(:email, :siret) do
  # The agent the entry without ProConnect opens the space as, in development
  # and test, which `db/seeds.rb` registers and names: the SIRET of the fake
  # procedure portal.
  def self.demonstration = new(email: 'agent.demonstration@fournisseur-exemple.gouv.fr', siret: '00000000000005')

  def registration = RequesterRegistration.includes(:procedures).find_by(siret:)

  def named? = registration&.names?(email) || false
end
