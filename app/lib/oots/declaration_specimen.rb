module Oots
  # A French declaration written by hand, from which `SpecimenMessages` renders
  # the combined submission the rules judge: two procedures resting on one
  # requirement, a combination of two evidence types meeting it, another meeting
  # the test requirement alone, one provider, one access point, and a data
  # service per evidence type — one delivering a structured format and a PDF,
  # one a PDF alone.
  #
  # The test requirement is met by a combination and declared by no procedure,
  # so that removing it from the message leaves one association dangling and no
  # other: what the refused specimen needs.
  #
  # The registry identifiers are drawn in order, so that two runs write the
  # same bytes.
  class DeclarationSpecimen
    REQUIREMENT = 'https://sr.oots.tech.ec.europa.eu/requirements/315cfd75-6605-49c4-b0fe-799833b41099'.freeze
    TEST_REQUIREMENT = 'https://sr.oots.tech.ec.europa.eu/requirements/00000000-0000-0000-0000-000000000000'.freeze

    STUDENT_STATUS = 'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/4daaf228-43fd-43fc-9148-a416c9a22464'.freeze
    ATTESTATION = 'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/869a6748-bfc5-4de6-a0b4-ec0420f6b6a4'.freeze
    DATA_MODEL = 'https://sr.oots.tech.ec.europa.eu/datamodels/student-status-1.0.0'.freeze

    PROVIDER = ['urn:cef.eu:names:identifier:EAS:0009', '13002526500013'].freeze
    ACCESS_SERVICE = ['urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR', 'AP_FR_01'].freeze

    def initialize(uuid: SequentialUuids.new(prefix: '5d6e7f80-0000-4000-8000'))
      @uuid = uuid
    end

    def declaration
      @declaration ||= Declaration.new(
        reference_frameworks:, requirements:, evidence_type_lists:, evidence_types:,
        data_services:, evidence_providers:, access_services:,
      )
    end

    def submission
      @submission ||= SubmitObjectsRequestBuilder.new(declaration:, uuid: SequentialUuids.new(prefix: '6e7f8091-0000-4000-8000')).render
    end

    # Forged from the submission rendered, the builder refusing to link to an
    # object the declaration does not hold.
    def submission_without_test_requirement
      document = Nokogiri::XML(submission)
      document.xpath("//rim:RegistryObject[rim:Slot/rim:SlotValue/sdg:Requirement/sdg:Identifier='#{TEST_REQUIREMENT}']",
        OotsNamespaces::NAMESPACES).each(&:remove)

      document.to_xml
    end

    private

    def drawn = @uuid.next

    def requirements
      [
        Declaration::Requirement.new(
          registry_object_id: drawn, identifier: REQUIREMENT,
          names: { 'EN' => 'Proof of student status', 'FR' => 'Preuve du statut étudiant' },
          descriptions: { 'EN' => 'Proof that the person is enrolled in higher education.' },
        ),
        Declaration::Requirement.new(
          registry_object_id: drawn, identifier: TEST_REQUIREMENT,
          names: { 'EN' => '(TEST) Test Requirement' }, descriptions: {},
        ),
      ]
    end

    def reference_frameworks
      [
        framework('a3c1e7b2-5d4f-4a6b-8c9d-0e1f2a3b4c5d', 'T1', 'Demande de bourse', 'Applying for a study grant'),
        framework('b4d2f8c3-6e5a-4b7c-9d0e-1f2a3b4c5d6e', 'T2', 'Inscription en master', 'Applying for a master programme'),
      ]
    end

    def framework(identifier, procedure_code, french, english)
      Declaration::ReferenceFramework.new(
        registry_object_id: drawn, identifier:, procedure_code:, country: 'FR',
        titles: { 'FR' => french, 'EN' => english }, descriptions: { 'FR' => "#{french} & suivi" },
        requirements: [REQUIREMENT],
      )
    end

    def evidence_type_lists
      [
        Declaration::EvidenceTypeList.new(
          registry_object_id: drawn, identifier: '91ecb80f-c74a-48bd-ad43-2a6f1bdb5a7d',
          names: { 'FR' => 'Statut étudiant et attestation' }, match_type: nil, match_descriptions: {},
          country: 'FR', requirement: REQUIREMENT, evidence_types: [STUDENT_STATUS, ATTESTATION],
        ),
        Declaration::EvidenceTypeList.new(
          registry_object_id: drawn, identifier: '7f3e2d1c-0b9a-4876-a543-210fedcba987',
          names: { 'EN' => 'Test evidence type list' }, match_type: nil, match_descriptions: {},
          country: 'FR', requirement: TEST_REQUIREMENT, evidence_types: [ATTESTATION],
        ),
      ]
    end

    def evidence_types
      [
        Declaration::EvidenceType.new(
          registry_object_id: drawn, classification: STUDENT_STATUS,
          titles: { 'EN' => 'Student status', 'FR' => 'Statut étudiant' }, descriptions: {},
          distributions: [{ 'format' => 'application/json', 'conforms_to' => DATA_MODEL }],
        ),
        Declaration::EvidenceType.new(
          registry_object_id: drawn, classification: ATTESTATION,
          titles: { 'FR' => "Attestation d'inscription" }, descriptions: {}, distributions: [],
        ),
      ]
    end

    def data_services
      [
        service('1e4a95b7-87b9-45cb-a6f3-4f4cba63a8fb', STUDENT_STATUS, [
          { 'format' => 'application/json', 'languages' => [], 'conforms_to' => DATA_MODEL },
          { 'format' => 'application/pdf', 'languages' => ['FR'], 'conforms_to' => nil },
        ]),
        service('2f5b06c8-98ca-46dc-b704-5a5dcb74b90c', ATTESTATION, [
          { 'format' => 'application/pdf', 'languages' => %w[FR EN], 'conforms_to' => nil },
        ]),
      ]
    end

    def service(identifier, evidence_type, distributions)
      Declaration::DataService.new(
        registry_object_id: drawn, identifier:, evidence_type:, distributions:,
        titles: { 'FR' => 'Statut étudiant (MESRI)' }, descriptions: {}, level_of_assurance: 'Substantial',
        notes: { 'FR' => 'Gratuit' }, evidence_provider: PROVIDER, access_service: ACCESS_SERVICE,
      )
    end

    def evidence_providers
      [
        Declaration::EvidenceProvider.new(
          registry_object_id: drawn, identifier: PROVIDER.last, scheme_id: PROVIDER.first,
          names: { 'FR' => "Ministère de l'Enseignement supérieur et de la Recherche" },
          address: { 'PostCode' => '75005', 'PostCityName' => 'Paris', 'AdminUnitLevel1' => 'FR' }, country: 'FR',
        ),
      ]
    end

    def access_services
      [
        Declaration::AccessService.new(
          registry_object_id: drawn, identifier: ACCESS_SERVICE.last, scheme_id: ACCESS_SERVICE.first,
          names: { 'EN' => 'AP_FR_01' }, conforms_to: %w[oots-edm:v1.2 oots-edm:v2.0],
        ),
      ]
    end
  end
end
