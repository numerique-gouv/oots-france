require 'rails_helper'

RSpec.describe Declaration::Revision do
  subject(:revision) do
    described_class.new(wording:, uuid: Oots::SequentialUuids.new(prefix: '12345678-0000-4000-8000'),
      semantic_repository: 'https://sr.acc.oots.tech.ec.europa.eu')
  end

  let(:wording) do
    { titles: { 'EN' => 'Diploma', 'FR' => 'Diplôme' }, descriptions: { 'EN' => 'A diploma.', 'FR' => '' },
      formats: ['application/pdf'], level_of_assurance: 'Substantial' }
  end
  let(:declaration) { french_directories.read }
  let(:other_requirement) do
    Declaration::Requirement.new(identifier: FrenchDeclarationAnswers::OTHER_REQUIREMENT,
      names: { 'EN' => 'Proof of enrolment' }, descriptions: {})
  end

  def service_of(revised, classification) = revised.data_services.find { |service| service.evidence_type == classification }

  describe '#add' do
    subject(:revised) { revision.add(declaration, other_requirement) }

    let(:added) { revised.evidence_types.find { |type| type.key.include?('12345678') } }

    it 'adds a type under a French classification of the environment, with no distribution of its own' do
      expect(added).to have_attributes(classification: %r{\Ahttps://sr\.acc\.oots\.tech\.ec\.europa\.eu/evidencetypeclassifications/FR/\h{8}-},
        titles: { 'EN' => 'Diploma', 'FR' => 'Diplôme' }, descriptions: { 'EN' => 'A diploma.' }, distributions: [])
    end

    it 'gives it a data service carrying the same wording and the formats, bound to the provider and access point France publishes' do
      expect(service_of(revised, added.key)).to have_attributes(
        identifier: /\A12345678-/, titles: added.titles, descriptions: added.descriptions, level_of_assurance: 'Substantial',
        distributions: [{ 'format' => 'application/pdf', 'languages' => [], 'conforms_to' => nil }],
        evidence_provider: declaration.evidence_providers.sole.key, access_service: declaration.access_services.sole.key,
      )
    end

    it 'meets the requirement by a combination of this type alone, named after it, and carries the requirement' do
      list = revised.evidence_type_lists.find { |found| found.requirement == other_requirement.key }

      expect(list).to have_attributes(names: { 'EN' => 'Diploma' }, country: 'FR', match_type: nil, evidence_types: [added.key])
      expect(revised.requirements).to include(other_requirement)
    end

    it 'keeps everything else as read' do
      expect(revised.evidence_types).to include(*declaration.evidence_types)
      expect(revised.reference_frameworks).to eq(declaration.reference_frameworks)
      expect(revised.missing).to be_empty
    end

    it 'adds an alternative beside the combination France already publishes for the requirement' do
      taken = declaration.requirements.find { |found| found.key == FrenchDeclarationAnswers::REQUIREMENT }
      lists = revision.add(declaration, taken).evidence_type_lists.select { |list| list.requirement == taken.key }

      expect(lists.size).to eq(2)
      expect(lists).to include(declaration.evidence_type_lists.sole)
      expect(revision.add(declaration, taken).requirements.count { |found| found.key == taken.key }).to eq(1)
    end

    it 'refuses a requirement France declares NoMatch for' do
      no_match = Declaration::EvidenceTypeList.new(identifier: 'ffffffff-0000-4000-8000-000000000009', names: {}, match_type: 'NoMatch',
        match_descriptions: {}, country: 'FR', requirement: other_requirement.key, evidence_types: [])

      expect { revision.add(declaration.with(evidence_type_lists: [*declaration.evidence_type_lists, no_match]), other_requirement) }
        .to raise_error(described_class::Refusal) { |refusal| expect(refusal.key).to eq(:requirement_no_match) }
    end

    it 'refuses when France publishes two access points, saying how many' do
      two = declaration.with(access_services: [*declaration.access_services,
                                               declaration.access_services.sole.with(identifier: 'AP_FR_02')])

      expect { revision.add(two, other_requirement) }.to raise_error(described_class::Refusal) { |refusal|
        expect(refusal).to have_attributes(key: :french_parties, errors: [a_string_including('1 fournisseur', "2 point(s) d'accès")])
      }
    end
  end

  describe '#change' do
    subject(:revised) { revision.change(declaration, FrenchDeclarationAnswers::STUDENT_STATUS) }

    let(:wording) do
      { titles: { 'EN' => 'Student status, renamed', 'FR' => 'Statut' }, descriptions: { 'EN' => '', 'FR' => '' },
        formats: ['application/json'], level_of_assurance: 'High' }
    end

    let(:type) { revised.evidence_types.find { |found| found.key == FrenchDeclarationAnswers::STUDENT_STATUS } }

    it 'keeps the classification, the identifier of the service and the distribution published with its data model' do
      service = service_of(revised, FrenchDeclarationAnswers::STUDENT_STATUS)

      expect(service).to have_attributes(identifier: 'ffffffff-0000-4000-8000-000000000006', level_of_assurance: 'High',
        distributions: [{ 'format' => 'application/json', 'languages' => [],
                          'conforms_to' => 'https://sr.oots.tech.ec.europa.eu/datamodels/student-status' }])
      expect(type.distributions).to eq(declaration.evidence_types.first.distributions)
    end

    it 'writes the same names on the type and its service' do
      expect(type.titles).to eq('EN' => 'Student status, renamed', 'FR' => 'Statut')
      expect(service_of(revised, type.key).titles).to eq(type.titles)
    end

    it 'keeps the languages it is not given as read' do
      published = declaration.with(evidence_types: declaration.evidence_types.map do |found|
        found.with(titles: found.titles.merge('DE' => 'Studentenstatus'))
      end)

      expect(revision.change(published, FrenchDeclarationAnswers::STUDENT_STATUS).evidence_types.first.titles)
        .to include('DE' => 'Studentenstatus')
    end

    it 'does not rename a combination of two types' do
      expect(revised.evidence_type_lists.sole.names).to eq(declaration.evidence_type_lists.sole.names)
    end

    context 'when the type alone meets the requirement' do
      let(:declaration) do
        answers = french_answers.merge(
          { 'requirement-id' => FrenchDeclarationAnswers::REQUIREMENT, 'country-code' => 'FR' } =>
            answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT, lists: [evidence_type_list(types: [student_status_type])])),
        )
        french_directories(answers).read
      end

      it 'carries its new English name onto that combination' do
        expect(revised.evidence_type_lists.sole.names).to include('EN' => 'Student status, renamed')
      end
    end

    context 'when a format is added to a service publishing PDF and JSON without a data model' do
      let(:declaration) do
        distributions = %w[application/pdf application/json].map { |format| "<sdg:DistributedAs><sdg:Format>#{format}</sdg:Format></sdg:DistributedAs>" }
        french_directories(french_answers(student_status_service: student_status_service(distributions:))).read
      end
      let(:wording) { super().merge(formats: %w[image/png application/pdf application/json]) }

      it 'distributes the service in all three, and gives the type none of them' do
        expect(service_of(revised, FrenchDeclarationAnswers::STUDENT_STATUS).distributions.pluck('format'))
          .to eq(%w[application/json image/png application/pdf])
        expect(type.distributions.pluck('format')).not_to include('image/png', 'application/pdf')
      end
    end

    it 'refuses a type the directories, read again, publish under two services' do
      second = declaration.data_services.sole.with(identifier: 'ffffffff-0000-4000-8000-000000000007')

      expect { revision.change(declaration.with(data_services: [*declaration.data_services, second]), FrenchDeclarationAnswers::STUDENT_STATUS) }
        .to raise_error(described_class::Refusal) { |refusal|
          expect(refusal).to have_attributes(key: :evidence_type_services, errors: [a_string_including('2 services')])
        }
    end

    it 'refuses a type published under no service' do
      expect { revision.change(declaration, FrenchDeclarationAnswers::ATTESTATION) }
        .to raise_error(described_class::Refusal) { |refusal| expect(refusal.key).to eq(:evidence_type_services) }
    end
  end

  # A key absent from FAILURES has no wording, and the console would render an
  # empty alert title.
  it 'refuses only under keys the application knows how to say' do
    keys = Rails.root.join('app/models/declaration/revision.rb').read.scan(/Refusal\.new\(:(\w+)/).flatten.map(&:to_sym)

    expect(keys).to all(be_in(ApplicationInteractor::FAILURES))
    expect(keys.size).to eq(5)
  end
end
