# The console addresses its own pages by the last segment of the identifier
# URL rather than by the URL itself: the host differs between acceptance and
# production — `sr.acc.oots.tech.ec.europa.eu` and `sr.oots.tech.ec.europa.eu`.
module SemanticRepositoryAsset
  extend ActiveSupport::Concern

  UUID = Uuid::PATTERN

  # The midfix `R-EB-SUB-C001` admits names the environment, and production has
  # none.
  def self.base_url(environment)
    environment == CommonServicesInstance::PRODUCTION ? 'https://sr.oots.tech.ec.europa.eu' : "https://sr.#{environment}.oots.tech.ec.europa.eu"
  end

  def uuid = id&.split('/')&.last

  # A directory is not obliged to publish a name, and a row named after nothing
  # would be a row nobody can click.
  def display_name = label || uuid
end
