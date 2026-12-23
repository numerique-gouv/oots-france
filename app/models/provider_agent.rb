ProviderAgent = Data.define(:email, :siret) do
  # Under a SIRET no other fixture registers, so that a run of the end-to-end
  # suite on the database `db/seeds.rb` filled leaves it alone.
  def self.demonstration = new(email: 'agent.demonstration@fournisseur-exemple.gouv.fr', siret: '00000000000007')

  def domain = Agent.new(email:).domain

  def registration = RequesterRegistration.includes(:procedures).find_by(siret:)
end
