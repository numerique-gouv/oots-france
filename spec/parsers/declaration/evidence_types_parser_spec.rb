require 'rails_helper'

RSpec.describe Declaration::EvidenceTypesParser do
  def read(list) = described_class.new(answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT, lists: [list])))

  it 'refuses an element of a combination a declaration does not hold' do
    list = evidence_type_list.sub('<sdg:Jurisdiction>', '<sdg:Ailleurs>X</sdg:Ailleurs><sdg:Jurisdiction>')

    expect { read(list) }.to raise_error(CommonServicesError, /sdg:Ailleurs/)
  end

  it 'refuses a combination without identifier' do
    expect { read(evidence_type_list(identifier: '')) }.to raise_error(CommonServicesError, /sdg:Identifier/)
  end

  it 'reads a declared NoMatch, with its reason' do
    list = evidence_type_list(types: []).sub('<sdg:Jurisdiction>',
      '<sdg:MatchType>NoMatch</sdg:MatchType><sdg:MatchDescription lang="FR">Aucun</sdg:MatchDescription><sdg:Jurisdiction>')

    expect(read(list).evidence_type_lists.sole).to have_attributes(match_type: 'NoMatch', match_descriptions: { 'FR' => 'Aucun' }, evidence_types: [])
  end

  it 'refuses what it does not hold however deep it sits' do
    list = evidence_type_list.sub('</sdg:StructuredEvidenceTypeDistribution>', '<sdg:Transformation>x</sdg:Transformation></sdg:StructuredEvidenceTypeDistribution>')

    expect { read(list) }.to raise_error(CommonServicesError, /sdg:Transformation/)
  end

  # Another country's combination is not read, so not judged.
  it 'reads past a combination of another country, whatever it carries' do
    german = evidence_type_list(identifier: 'abababab-0000-4000-8000-00000000000a', types: [attestation_type])
      .sub('<sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1>',
        '<sdg:AdminUnitLevel1>DE</sdg:AdminUnitLevel1><sdg:AdditionalJurisdictionClassification>BE</sdg:AdditionalJurisdictionClassification>')
    parser = described_class.new(answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT, lists: [evidence_type_list, german])))

    expect(parser.evidence_type_lists.map(&:identifier)).to eq([FrenchDeclarationAnswers::LIST])
    expect(parser.evidence_types.map(&:key)).to contain_exactly(FrenchDeclarationAnswers::STUDENT_STATUS, FrenchDeclarationAnswers::ATTESTATION)
  end

  # Only a well-formed country code other than France's says « another country ».
  it 'refuses a combination whose jurisdiction is not a country code, rather than skip it' do
    list = evidence_type_list.sub('<sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1>', '<sdg:AdminUnitLevel1>fr</sdg:AdminUnitLevel1>')

    expect { read(list) }.to raise_error(CommonServicesError, /« fr »/)
  end

  it 'refuses a combination under two jurisdictions, rather than skip it' do
    list = evidence_type_list.sub('</sdg:Jurisdiction>', '</sdg:Jurisdiction><sdg:Jurisdiction><sdg:AdminUnitLevel1>DE</sdg:AdminUnitLevel1></sdg:Jurisdiction>')
      .sub('<sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1>', '<sdg:AdminUnitLevel1>DE</sdg:AdminUnitLevel1>')

    expect { read(list) }.to raise_error(CommonServicesError, /sdg:Jurisdiction/)
  end

  it 'refuses an answer on several requirements' do
    two = answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT, lists: [evidence_type_list]),
      requirement(FrenchDeclarationAnswers::OTHER_REQUIREMENT, lists: [evidence_type_list]))

    expect { described_class.new(two) }.to raise_error(CommonServicesError, /2/)
  end
end
