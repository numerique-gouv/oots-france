require 'rails_helper'

# What a declaration cannot hold is refused, never dropped: a submission built
# from it would remove it from the directories.
RSpec.describe Declaration::DataServicesParser do
  def read(service) = described_class.new(answer('DataServiceEvidenceType', service)).data_services

  {
    'two titles of one language' => ['<sdg:Title lang="FR">Statut étudiant (MESRI)</sdg:Title>',
                                     '<sdg:Title lang="FR">Statut étudiant (MESRI)</sdg:Title><sdg:Title lang="FR">Doublon</sdg:Title>', /sdg:Title/],
    'a second level of assurance' => ['<sdg:AuthenticationLevelOfAssurance>Substantial</sdg:AuthenticationLevelOfAssurance>',
                                      '<sdg:AuthenticationLevelOfAssurance>Substantial</sdg:AuthenticationLevelOfAssurance>' \
                                      '<sdg:AuthenticationLevelOfAssurance>High</sdg:AuthenticationLevelOfAssurance>', /sdg:AuthenticationLevelOfAssurance/],
    'a provider without scheme' => [' schemeID="urn:cef.eu:names:identifier:EAS:0009"', '', /schemeID/],
    'a jurisdiction refined further' => ['<sdg:Jurisdiction><sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1></sdg:Jurisdiction></sdg:Publisher>',
                                         '<sdg:Jurisdiction><sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1><sdg:AdditionalJurisdictionClassification>X</sdg:AdditionalJurisdictionClassification></sdg:Jurisdiction></sdg:Publisher>',
                                         /sdg:AdditionalJurisdictionClassification/],
    'an address line a declaration does not know' => ['<sdg:PostCode>75005</sdg:PostCode>', '<sdg:PostCode>75005</sdg:PostCode><sdg:Elsewhere>X</sdg:Elsewhere>', /sdg:Elsewhere/],
    'a title without language' => ['<sdg:Title lang="FR">', '<sdg:Title>', /sdg:Title/],
    'an attribute a declaration does not hold' => ['<sdg:Identifier>ffffffff', '<sdg:Identifier schemeID="x">ffffffff', %r{Identifier/@schemeID}],
    'an attribute on an address line' => ['<sdg:PostCode>', '<sdg:PostCode listID="x">', %r{PostCode/@listID}],
    'a held name in another namespace' => ['<sdg:Title lang="FR">Statut étudiant (MESRI)</sdg:Title>',
                                           '<sdg:Title lang="FR">Statut étudiant (MESRI)</sdg:Title><x:Note xmlns:x="urn:x" lang="EN">Ailleurs</x:Note>', /x:Note/],
    'a held attribute in another namespace' => ['<sdg:Title lang="FR">', '<sdg:Title xmlns:x="urn:x" x:lang="EN" lang="FR">', %r{Title/@x:lang}],
    'a data service without access point' => [%r{<sdg:AccessService>.*</sdg:AccessService>}m, '', /sans point d'accès/],
  }.each do |case_name, (found, replaced, message)|
    it "refuses #{case_name}, naming it" do
      expect { read(student_status_service.sub(found, replaced)) }.to raise_error(CommonServicesError, message)
    end
  end

  it 'refuses an answer carrying a registry object it cannot read' do
    unreadable = answer('DataServiceEvidenceType', student_status_service, student_status_service(identifier: '99999999-0000-4000-8000-000000000009'))
      .sub('<rim:Slot name="DataServiceEvidenceType">', '<rim:Slot name="Ailleurs">')

    expect { described_class.new(unreadable) }
      .to raise_error(CommonServicesError, I18n.t('parsers.declaration.response.unread', count: 1))
  end

  it 'refuses a registry object carrying a second data service' do
    doubled = answer('DataServiceEvidenceType', student_status_service)
      .sub('</rim:SlotValue></rim:Slot></rim:RegistryObject>', "#{student_status_service(identifier: '99999999-0000-4000-8000-000000000009')}</rim:SlotValue></rim:Slot></rim:RegistryObject>")

    expect { described_class.new(doubled) }
      .to raise_error(CommonServicesError, I18n.t('parsers.declaration.response.unread', count: 1))
  end

  it 'reads several versions of the EDM an access point speaks' do
    service = student_status_service.sub('<sdg:ConformsTo>oots-edm:v2.0</sdg:ConformsTo>',
      '<sdg:ConformsTo>oots-edm:v1.2</sdg:ConformsTo><sdg:ConformsTo>oots-edm:v2.0</sdg:ConformsTo>')

    expect(read(service).sole.access_service.conforms_to).to eq(%w[oots-edm:v1.2 oots-edm:v2.0])
  end
end
