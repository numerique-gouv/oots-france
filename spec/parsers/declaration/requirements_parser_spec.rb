require 'rails_helper'

RSpec.describe Declaration::RequirementsParser do
  it 'refuses a procedure declared on several procedure codes' do
    framework = framework('11111111-0000-4000-8000-000000000001', 'T1', 'FR')
      .sub('</sdg:RelatedTo>', '</sdg:RelatedTo><sdg:RelatedTo><sdg:Identifier>T2</sdg:Identifier></sdg:RelatedTo>')

    expect { described_class.new(answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT, frameworks: [framework]))) }
      .to raise_error(CommonServicesError, /sdg:RelatedTo/)
  end
end
