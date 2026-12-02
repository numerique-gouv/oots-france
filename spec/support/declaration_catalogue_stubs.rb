# The Evidence Broker's catalogue as `Directories::RequirementCatalogue` reads
# it for the pages of France's declaration, without leaving the machine.
module DeclarationCatalogueStubs
  OTHER_REQUIREMENT = 'https://sr.oots.tech.ec.europa.eu/requirements/8f1b2c3d-4e5f-4a6b-9c7d-0e1f2a3b4c5d'.freeze

  def catalogue_requirement(identifier, name, description = nil)
    Declaration::Requirement.new(identifier:, names: { 'EN' => name }, descriptions: description ? { 'EN' => description } : {})
  end

  # The specimen's two requirements, and one France has declared nothing for.
  def default_catalogue
    [
      catalogue_requirement(Oots::DeclarationSpecimen::REQUIREMENT, 'Proof of student status'),
      catalogue_requirement(Oots::DeclarationSpecimen::TEST_REQUIREMENT, '(TEST) Test Requirement'),
      catalogue_requirement(OTHER_REQUIREMENT, 'Proof of residence', 'Where the person lives.'),
    ]
  end

  def stub_declaration_catalogue(requirements = default_catalogue)
    catalogue = instance_double(Directories::RequirementCatalogue, requirements:)
    allow(catalogue).to receive(:find) { |identifier| requirements.find { |found| found.identifier == identifier } }
    allow(Directories::RequirementCatalogue).to receive(:new).and_return(catalogue)
    catalogue
  end

  def stub_unreadable_declaration_catalogue
    catalogue = instance_double(Directories::RequirementCatalogue)
    allow(catalogue).to receive(:requirements).and_raise(CommonServicesError.new('Evidence Broker injoignable'))
    allow(Directories::RequirementCatalogue).to receive(:new).and_return(catalogue)
  end
end

RSpec.configure do |config|
  config.include DeclarationCatalogueStubs
end
