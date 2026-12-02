require 'rails_helper'

RSpec.describe Declaration::RequirementsParser do
  it 'refuses a procedure declared on several procedure codes' do
    framework = framework('11111111-0000-4000-8000-000000000001', 'T1', 'FR')
      .sub('</sdg:RelatedTo>', '</sdg:RelatedTo><sdg:RelatedTo><sdg:Identifier>T2</sdg:Identifier></sdg:RelatedTo>')

    expect { described_class.new(answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT, frameworks: [framework]))) }
      .to raise_error(CommonServicesError, /sdg:RelatedTo/)
  end

  # `EvidenceTypeList` is read past here, the evidence types query reading it.
  it 'refuses, rather than read past, an element of another namespace bearing the name of one it reads past' do
    stranger = '<x:EvidenceTypeList xmlns:x="urn:x"><x:Identifier>1</x:Identifier></x:EvidenceTypeList>'

    expect { described_class.new(answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT, lists: [stranger]))) }
      .to raise_error(CommonServicesError, /x:EvidenceTypeList/)
  end
end
