require 'rails_helper'

RSpec.describe Directories::FrenchDeclaration do
  subject(:declaration) { french_directories(answers).read }

  let(:answers) { french_answers }

  it 'reads the two procedures France declares on the requirement, and no procedure of another country' do
    expect(declaration.reference_frameworks.map { [it.identifier, it.procedure_code, it.country, it.requirements] }).to eq([
      ['11111111-0000-4000-8000-000000000001', 'T1', 'FR', [FrenchDeclarationAnswers::REQUIREMENT]],
      ['22222222-0000-4000-8000-000000000002', 'T2', 'FR', [FrenchDeclarationAnswers::REQUIREMENT]],
    ])
  end

  it 'reads every wording in every language published' do
    expect(declaration.reference_frameworks.first.titles).to eq('FR' => 'Démarche T1', 'EN' => 'Procedure T1')
    expect(declaration.requirements.sole.names).to eq('EN' => 'Proof of enrolment', 'FR' => "Preuve d'inscription")
  end

  # `EB:ERR:0001` on the second requirement: France publishes nothing there,
  # which is an answer and not a failure.
  it 'reads the combination of two types on the one requirement France meets' do
    expect(declaration.evidence_type_lists.sole).to have_attributes(
      identifier: FrenchDeclarationAnswers::LIST, requirement: FrenchDeclarationAnswers::REQUIREMENT, country: 'FR', evidence_types: [FrenchDeclarationAnswers::STUDENT_STATUS, FrenchDeclarationAnswers::ATTESTATION].sort,
    )
    expect(declaration.requirements.map(&:identifier)).to eq([FrenchDeclarationAnswers::REQUIREMENT])
  end

  it 'reads both distributions of a type, and none of a type publishing none' do
    expect(declaration.evidence_types.to_h { [it.classification, it.distributions.pluck('format')] }).to eq(
      FrenchDeclarationAnswers::STUDENT_STATUS => %w[application/json application/xml], FrenchDeclarationAnswers::ATTESTATION => [],
    )
  end

  it 'reads the data service of the first type with its provider and access point, linked by identifier' do
    expect(declaration.data_services.sole).to have_attributes(
      evidence_type: FrenchDeclarationAnswers::STUDENT_STATUS, level_of_assurance: 'Substantial',
      evidence_provider: ['urn:cef.eu:names:identifier:EAS:0009', '13002526500013'],
      access_service: ['urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR', 'AP_FR_01'],
    )
    expect(declaration.evidence_providers.sole.address).to eq('PostCode' => '75005', 'AdminUnitLevel1' => 'FR')
    expect(declaration.access_services.sole.conforms_to).to eq(%w[oots-edm:v2.0])
  end

  it 'gives no object a registry identifier, which only the base draws' do
    expect(declaration.entries.map(&:registry_object_id)).to all(be_nil)
  end

  it 'refuses, naming them, the elements the base cannot hold rather than lose them' do
    answers[{ 'evidence-type-classification' => FrenchDeclarationAnswers::STUDENT_STATUS, 'country-code' => 'FR' }] =
      answer('DataServiceEvidenceType', student_status_service.sub(
        '</sdg:DataServiceEvidenceType>',
        '<sdg:EvidenceProviderClassification><sdg:Type>string</sdg:Type></sdg:EvidenceProviderClassification></sdg:DataServiceEvidenceType>',
      ))

    expect { declaration }.to raise_error(CommonServicesError, /sdg:EvidenceProviderClassification/)
  end

  context 'when the answers carry what France does not declare, or the same thing twice' do
    let(:answers) do
      german = evidence_type_list(identifier: 'abababab-0000-4000-8000-00000000000a', types: [attestation_type])
        .sub('<sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1>', '<sdg:AdminUnitLevel1>DE</sdg:AdminUnitLevel1>')

      french_answers.merge(
        { 'country-code' => 'FR' } => answer('Requirement',
          requirement(FrenchDeclarationAnswers::REQUIREMENT, frameworks: [framework('11111111-0000-4000-8000-000000000001', 'T1', 'FR')]),
          requirement(FrenchDeclarationAnswers::OTHER_REQUIREMENT, frameworks: [framework('11111111-0000-4000-8000-000000000001', 'T1', 'FR')])),
        { 'requirement-id' => FrenchDeclarationAnswers::REQUIREMENT, 'country-code' => 'FR' } =>
          answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT, lists: [evidence_type_list(types: [student_status_type]), german])),
      )
    end

    it 'keeps a combination of another country out' do
      expect(declaration.evidence_type_lists.map(&:identifier)).to eq([FrenchDeclarationAnswers::LIST])
      expect(declaration.evidence_types.map(&:key)).to eq([FrenchDeclarationAnswers::STUDENT_STATUS])
    end

    it 'holds once a procedure declared on two requirements, linked to both' do
      expect(declaration.reference_frameworks.sole.requirements)
        .to eq([FrenchDeclarationAnswers::REQUIREMENT, FrenchDeclarationAnswers::OTHER_REQUIREMENT].sort)
    end
  end

  it 'refuses a combination published under two requirements' do
    answers[{ 'requirement-id' => FrenchDeclarationAnswers::OTHER_REQUIREMENT, 'country-code' => 'FR' }] =
      answer('Requirement', requirement(FrenchDeclarationAnswers::OTHER_REQUIREMENT, lists: [evidence_type_list]))

    expect { declaration }.to raise_error(CommonServicesError, /#{FrenchDeclarationAnswers::LIST}/o)
  end

  it 'refuses an answer on another requirement than the one asked about' do
    answers[{ 'requirement-id' => FrenchDeclarationAnswers::OTHER_REQUIREMENT, 'country-code' => 'FR' }] =
      answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT, lists: [evidence_type_list]))

    expect { declaration }.to raise_error(CommonServicesError, /#{FrenchDeclarationAnswers::OTHER_REQUIREMENT}/o)
  end

  it 'sweeps a requirement a French procedure declares, even one the catalogue leaves out' do
    answers[{}] = answer('Requirement', requirement(FrenchDeclarationAnswers::OTHER_REQUIREMENT))

    expect(declaration.evidence_type_lists.map(&:requirement)).to eq([FrenchDeclarationAnswers::REQUIREMENT])
  end

  # An answer to a French question that carries no French combination is not
  # « nothing published », which the directory says by EB:ERR:0001.
  it 'refuses an answer carrying only another country\'s combination' do
    german = evidence_type_list(identifier: 'abababab-0000-4000-8000-00000000000a', types: [attestation_type])
      .sub('<sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1>', '<sdg:AdminUnitLevel1>DE</sdg:AdminUnitLevel1>')
    answers[{ 'requirement-id' => FrenchDeclarationAnswers::OTHER_REQUIREMENT, 'country-code' => 'FR' }] =
      answer('Requirement', requirement(FrenchDeclarationAnswers::OTHER_REQUIREMENT, lists: [german]))

    expect { declaration }.to raise_error(CommonServicesError, /Evidence Broker/)
  end

  it 'refuses a data service of another type than the one asked about' do
    answers[{ 'evidence-type-classification' => FrenchDeclarationAnswers::STUDENT_STATUS, 'country-code' => 'FR' }] =
      answer('DataServiceEvidenceType', student_status_service(classification: FrenchDeclarationAnswers::ATTESTATION))

    expect { declaration }.to raise_error(CommonServicesError, /Data Service Directory/)
  end

  it 'refuses a catalogue entry it cannot read, rather than sweep one requirement less' do
    answers[{}] = answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT), requirement(FrenchDeclarationAnswers::OTHER_REQUIREMENT))
      .sub('<rim:Slot name="Requirement">', '<rim:Slot name="Ailleurs">')

    expect { declaration }.to raise_error(CommonServicesError, /Evidence Broker/)
  end

  it 'refuses a procedure published differently under two requirements' do
    answers[{ 'country-code' => 'FR' }] = answer('Requirement',
      requirement(FrenchDeclarationAnswers::REQUIREMENT, frameworks: [framework('11111111-0000-4000-8000-000000000001', 'T1', 'FR')]),
      requirement(FrenchDeclarationAnswers::OTHER_REQUIREMENT, frameworks: [framework('11111111-0000-4000-8000-000000000001', 'T2', 'FR')]))

    expect { declaration }.to raise_error(CommonServicesError, /11111111/)
  end

  # Keeping either copy would publish one and lose the other.
  it 'refuses the same object published differently by two answers' do
    answers[{ 'requirement-id' => FrenchDeclarationAnswers::OTHER_REQUIREMENT, 'country-code' => 'FR' }] =
      answer('Requirement', requirement(FrenchDeclarationAnswers::OTHER_REQUIREMENT,
        lists: [evidence_type_list(identifier: 'cdcdcdcd-0000-4000-8000-00000000000b', types: [student_status_type(title: 'Autre')])]))

    expect { declaration }.to raise_error(CommonServicesError, /#{Regexp.escape(FrenchDeclarationAnswers::STUDENT_STATUS)}/o)
  end

  context 'when a directory refuses otherwise than by publishing nothing' do
    let(:answers) { french_answers.merge({ 'requirement-id' => FrenchDeclarationAnswers::OTHER_REQUIREMENT, 'country-code' => 'FR' } => refusal('EB:ERR:0002')) }

    it 'raises naming the directory, the question and the reason' do
      expect { declaration }.to raise_error(CommonServicesError) { |error|
        expect(error.message).to start_with('Evidence Broker : EB:ERR:0002')
        expect(error.message).to include(CGI.escape(FrenchDeclarationAnswers::OTHER_REQUIREMENT))
        expect(error.code).to eq('EB:ERR:0002')
      }
    end
  end

  context 'when a directory does not answer' do
    let(:answers) do
      french_answers.merge({ 'evidence-type-classification' => FrenchDeclarationAnswers::STUDENT_STATUS, 'country-code' => 'FR' } =>
        CommonServicesError.new('injoignable'))
    end

    it 'raises naming the directory' do
      expect { declaration }.to raise_error(CommonServicesError, /\AData Service Directory : injoignable/)
    end
  end

  # Without it, a difference computed on answers an hour old would have France
  # submit blind.
  it 'reads past the cache unless given its own clients' do
    allow(CommonServicesQuery).to receive(:new).and_call_original

    described_class.new

    expect(CommonServicesQuery).to have_received(:new).with(CommonServicesInstance::EVIDENCE_BROKER, instance: be_a(CommonServicesInstance), fresh: true)
    expect(CommonServicesQuery).to have_received(:new).with(CommonServicesInstance::DATA_SERVICE_DIRECTORY, instance: be_a(CommonServicesInstance), fresh: true)
  end

  # The catalogue question names no country, and would otherwise go to the
  # instance `PAYS_SERVICES_COMMUNS` designates.
  it "asks France's instances, whatever country the deployment's queries default to" do
    allow(Settings).to receive(:common_services_country_code).and_return('IT')
    allow(CommonServicesQuery).to receive(:new).and_call_original

    described_class.new

    [CommonServicesInstance::EVIDENCE_BROKER, CommonServicesInstance::DATA_SERVICE_DIRECTORY].each do |service|
      expect(CommonServicesQuery).to have_received(:new)
        .with(service, instance: having_attributes(name: start_with("fr.#{service}.")), fresh: true)
    end
  end
end
