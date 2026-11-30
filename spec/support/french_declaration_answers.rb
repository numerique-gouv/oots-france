# What the directories publish for France, written to measure for the specs of
# `Directories::FrenchDeclaration` and of the interactors reading through it:
# no capture holds a French combination of two types, nor a type with two
# distributions, and a capture is signed over its bytes so none can be edited.
#
# `FakeQuery` answers each question by its parameters, the cache and the
# signature being `CommonServicesQuery`'s affair and tested there.
module FrenchDeclarationAnswers
  REQUIREMENT = 'https://sr.oots.tech.ec.europa.eu/requirements/aaaaaaaa-0000-4000-8000-000000000001'.freeze
  OTHER_REQUIREMENT = 'https://sr.oots.tech.ec.europa.eu/requirements/bbbbbbbb-0000-4000-8000-000000000002'.freeze
  STUDENT_STATUS = 'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/cccccccc-0000-4000-8000-000000000003'.freeze
  ATTESTATION = 'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/dddddddd-0000-4000-8000-000000000004'.freeze
  LIST = 'eeeeeeee-0000-4000-8000-000000000005'.freeze

  class FakeQuery
    def initialize(answers) = @answers = answers

    def search(parameters, parser:)
      answer = @answers.fetch(parameters.except(:queryId).transform_keys(&:to_s)) do
        raise KeyError, "Question non prévue : #{parameters}"
      end
      raise answer if answer.is_a?(Exception)

      parser.new(answer)
    end
  end

  NAMESPACES = 'xmlns:query="urn:oasis:names:tc:ebxml-regrep:xsd:query:4.0" ' \
               'xmlns:rim="urn:oasis:names:tc:ebxml-regrep:xsd:rim:4.0" ' \
               'xmlns:rs="urn:oasis:names:tc:ebxml-regrep:xsd:rs:4.0" ' \
               'xmlns:sdg="http://data.europa.eu/p4s" ' \
               'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"'.freeze

  VERSION = '<rim:Slot name="SpecificationIdentifier"><rim:SlotValue xsi:type="rim:StringValueType">' \
            '<rim:Value>oots-cs:v2.0</rim:Value></rim:SlotValue></rim:Slot>'.freeze

  # The questions `Directories::FrenchDeclaration` asks, answered as the
  # directories would for a France publishing two procedures on one
  # requirement, one combination of two types on it, nothing on a second
  # requirement, and a data service for the first type only.
  def french_answers(student_status_service: student_status_service(), attestation_service: nil)
    {
      {} => answer('Requirement', requirement(REQUIREMENT), requirement(OTHER_REQUIREMENT)),
      { 'country-code' => 'FR' } => answer('Requirement', requirement(REQUIREMENT, frameworks: [
        framework('11111111-0000-4000-8000-000000000001', 'T1', 'FR'),
        framework('22222222-0000-4000-8000-000000000002', 'T2', 'FR'),
      ])),
      { 'requirement-id' => REQUIREMENT, 'country-code' => 'FR' } => answer('Requirement', requirement(REQUIREMENT,
        frameworks: [framework('33333333-0000-4000-8000-000000000003', 'T1', 'DE')],
        lists: [evidence_type_list])),
      { 'requirement-id' => OTHER_REQUIREMENT, 'country-code' => 'FR' } => refusal('EB:ERR:0001'),
      { 'evidence-type-classification' => STUDENT_STATUS, 'country-code' => 'FR' } =>
        student_status_service ? answer('DataServiceEvidenceType', student_status_service) : refusal('DSD:ERR:0001'),
      { 'evidence-type-classification' => ATTESTATION, 'country-code' => 'FR' } =>
        attestation_service ? answer('DataServiceEvidenceType', attestation_service) : refusal('DSD:ERR:0001'),
    }
  end

  def french_directories(answers = french_answers)
    query = FakeQuery.new(answers)

    Directories::FrenchDeclaration.new(
      evidence_broker: EvidenceBrokerClient.new(query:),
      data_service_directory: DataServiceDirectoryClient.new(query:),
    )
  end

  def answer(slot, *records)
    objects = records.map do |record|
      %(<rim:RegistryObject id="urn:uuid:#{SecureRandom.uuid}"><rim:Slot name="#{slot}">) +
        %(<rim:SlotValue xsi:type="rim:AnyValueType">#{record}</rim:SlotValue></rim:Slot></rim:RegistryObject>)
    end

    %(<query:QueryResponse #{NAMESPACES} status="urn:oasis:names:tc:ebxml-regrep:ResponseStatusType:Success">) +
      %(#{VERSION}<rim:RegistryObjectList>#{objects.join}</rim:RegistryObjectList></query:QueryResponse>)
  end

  def refusal(code)
    %(<query:QueryResponse #{NAMESPACES} status="urn:oasis:names:tc:ebxml-regrep:ResponseStatusType:Failure">) +
      %(#{VERSION}<rs:Exception xsi:type="rs:ObjectNotFoundExceptionType" severity="urn:sr.oots.tech.ec.europa.eu:codes:ErrorSeverity:EDMErrorResponse:Error" ) +
      %(message="Refus #{code}" code="#{code}"/></query:QueryResponse>)
  end

  def requirement(identifier, frameworks: [], lists: [])
    "<sdg:Requirement><sdg:Identifier>#{identifier}</sdg:Identifier><sdg:Name lang=\"EN\">Proof of enrolment</sdg:Name><sdg:Name lang=\"FR\">Preuve d'inscription</sdg:Name>#{frameworks.join}#{lists.join}</sdg:Requirement>"
  end

  def framework(identifier, procedure_code, country)
    %(<sdg:ReferenceFramework><sdg:Identifier>#{identifier}</sdg:Identifier>) +
      %(<sdg:Title lang="FR">Démarche #{procedure_code}</sdg:Title><sdg:Title lang="EN">Procedure #{procedure_code}</sdg:Title>) +
      %(<sdg:RelatedTo><sdg:Identifier>#{procedure_code}</sdg:Identifier></sdg:RelatedTo>) +
      %(<sdg:Jurisdiction><sdg:AdminUnitLevel1>#{country}</sdg:AdminUnitLevel1></sdg:Jurisdiction></sdg:ReferenceFramework>)
  end

  def evidence_type_list(identifier: LIST, types: [student_status_type, attestation_type])
    "<sdg:EvidenceTypeList><sdg:Identifier>#{identifier}</sdg:Identifier><sdg:Name lang=\"FR\">Statut et attestation</sdg:Name>#{types.join}<sdg:Jurisdiction><sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1></sdg:Jurisdiction></sdg:EvidenceTypeList>"
  end

  def student_status_type(title: 'Statut étudiant')
    "<sdg:EvidenceType><sdg:EvidenceTypeClassification>#{STUDENT_STATUS}</sdg:EvidenceTypeClassification><sdg:Title lang=\"FR\">#{title}</sdg:Title><sdg:Title lang=\"EN\">Student status</sdg:Title>#{structured('application/json', 'https://sr.oots.tech.ec.europa.eu/datamodels/student-status')}#{structured('application/xml', 'https://sr.oots.tech.ec.europa.eu/datamodels/student-status-xml')}</sdg:EvidenceType>"
  end

  def attestation_type
    "<sdg:EvidenceType><sdg:EvidenceTypeClassification>#{ATTESTATION}</sdg:EvidenceTypeClassification><sdg:Title lang=\"FR\">Attestation</sdg:Title></sdg:EvidenceType>"
  end

  def structured(format, conforms_to)
    "<sdg:StructuredEvidenceTypeDistribution><sdg:Format>#{format}</sdg:Format>" \
      "<sdg:ConformsTo>#{conforms_to}</sdg:ConformsTo></sdg:StructuredEvidenceTypeDistribution>"
  end

  def student_status_service(identifier: 'ffffffff-0000-4000-8000-000000000006', classification: STUDENT_STATUS,
                             distributions: ['<sdg:DistributedAs><sdg:Format>application/json</sdg:Format>' \
                                             '<sdg:ConformsTo>https://sr.oots.tech.ec.europa.eu/datamodels/student-status</sdg:ConformsTo></sdg:DistributedAs>'],
                             level_of_assurance: 'Substantial')
    loa = level_of_assurance && "<sdg:AuthenticationLevelOfAssurance>#{level_of_assurance}</sdg:AuthenticationLevelOfAssurance>"

    %(<sdg:DataServiceEvidenceType><sdg:Identifier>#{identifier}</sdg:Identifier>) +
      %(<sdg:EvidenceTypeClassification>#{classification}</sdg:EvidenceTypeClassification>) +
      %(<sdg:Title lang="FR">Statut étudiant (MESRI)</sdg:Title>#{distributions.join}) +
      '<sdg:AccessService><sdg:Identifier schemeID="urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR">AP_FR_01</sdg:Identifier>' \
      '<sdg:Name lang="EN">AP_FR_01</sdg:Name><sdg:ConformsTo>oots-edm:v2.0</sdg:ConformsTo>' \
      '<sdg:Publisher><sdg:Identifier schemeID="urn:cef.eu:names:identifier:EAS:0009">13002526500013</sdg:Identifier>' \
      '<sdg:Name lang="FR">Ministère</sdg:Name><sdg:Address><sdg:PostCode>75005</sdg:PostCode><sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1></sdg:Address>' \
      '<sdg:Jurisdiction><sdg:AdminUnitLevel1>FR</sdg:AdminUnitLevel1></sdg:Jurisdiction></sdg:Publisher>' \
      "</sdg:AccessService>#{loa}</sdg:DataServiceEvidenceType>"
  end
end

RSpec.configure { |config| config.include FrenchDeclarationAnswers }
