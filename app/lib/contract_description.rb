# The OpenAPI description of the requester contract, `docs/openapi.yml`: the
# one description of it, written in French like the `erreur` of its refusals,
# served as JSON and rendered by Swagger UI. The suite holds the routes and
# their answers to it.
module ContractDescription
  FILE = Rails.root.join('docs/openapi.yml')

  def self.document = @document ||= Ractor.make_shareable(YAML.safe_load_file(FILE))

  def self.title = document.fetch('info').fetch('title')
end
