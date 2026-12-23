module ContractDescription
  FILE = Rails.root.join('docs/openapi.yml')

  def self.document = @document ||= Ractor.make_shareable(YAML.safe_load_file(FILE))

  def self.title = document.fetch('info').fetch('title')
end
