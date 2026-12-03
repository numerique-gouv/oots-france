FactoryBot.define do
  factory :ebms_identity do
    id { '00000000000002' }
    type_id { IdentifierScheme::FRENCH }

    initialize_with { new(**attributes) }
  end

  factory :address do
    country { 'FR' }

    initialize_with { new(**attributes) }
  end

  factory :access_point do
    id { 'AP_FR_01' }
    type_id { 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR' }

    # Announced by default, since chapter 3.1.4 gives `sdg:ConformsTo` a
    # cardinality of 1..n and the published Finnish response carries it: a mute
    # access point is the degraded case, and belongs to the specs that name it.
    conforms_to { [EdmSpecification.preferred.identifier] }

    # A correspondent's gateway, whose scheme is its own Member State's to
    # choose: the country-coded French one would make `AP_DE_01` announce
    # itself under a scheme Germany never registered.
    trait :foreign do
      id { 'AP_DE_01' }
      type_id { 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:oots' }
    end

    # The line France still speaks, and the line it does not: a gateway
    # announcing 1.2 alone is answered in 1.2, where one announcing 1.0 alone
    # is not answered at all.
    trait :legacy_line do
      conforms_to { [EdmSpecification::V1_2.identifier] }
    end

    trait :outdated do
      conforms_to { ['oots-edm:v1.0'] }
    end

    initialize_with { new(**attributes) }
  end

  factory :natural_person do
    # `Substantial` by default and not `High`: the level comes from the token,
    # and a person built at the highest would let code writing it as a constant
    # pass unnoticed. The sex and the place of birth stay absent, an evidence
    # subject carrying neither being the ordinary case.
    level_of_assurance { 'Substantial' }
    family_name { 'Dupont' }
    given_name { 'Sophie' }
    date_of_birth { '1965-11-25' }
    eidas_identifier { nil }

    initialize_with { new(**attributes) }
  end

  factory :legal_person do
    legal_name { 'Établissements Dupont & Fils' }
    eidas_identifier { 'FR/DE/A2635542Y' }

    initialize_with { new(**attributes) }
  end

  factory :evidence_type do
    id { 'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/oots/00000000-0000-0000-0000-000000000000' }
    distribution_formats { [EvidenceType::PDF] }
    descriptions { { 'EN' => 'Test evidence' } }

    initialize_with { new(**attributes) }
  end

  factory :reference_framework do
    id { '92c27c13-5c49-439b-a334-683d736a0cb7' }
    procedure_code { '00' }
    country { 'FR' }
    descriptions { { 'EN' => 'Test - FR - MS Procedure' } }

    initialize_with { new(**attributes) }
  end

  factory :requirement do
    id { 'https://sr.oots.tech.ec.europa.eu/requirements/00000000-0000-0000-0000-000000000000' }
    descriptions { { 'EN' => '(TEST) Test Requirement' } }
    details { { 'EN' => 'Member States may assign their own Evidence Types to this requirement.' } }
    reference_frameworks { [build(:reference_framework)] }

    initialize_with { new(**attributes) }
  end

  factory :evidence_type_list do
    id { '91ecb80f-c74a-48bd-ad43-2a6f1bdb5a7d' }
    country { 'FR' }
    descriptions { { 'EN' => 'FR - Test Evidence Type List' } }
    evidence_types { [build(:evidence_type)] }

    # A member state declaring it issues nothing under this jurisdiction
    # (chapter 3.2.4): empty on purpose, and saying so.
    trait :no_match do
      match_type { EvidenceTypeList::NO_MATCH }
      match_descriptions { { 'EN' => 'No MS-issued evidence available for SMEs in Dutch Speaking Community' } }
      evidence_types { [] }
    end

    initialize_with { new(**attributes) }
  end

  factory :data_service do
    id { '41170824-15d9-4c16-984e-63b75b937b8c' }
    evidence_type_classification { build(:evidence_type).id }
    distribution_format { EvidenceType::PDF }
    distribution_language { 'EN' }
    level_of_assurance { 'Substantial' }
    descriptions { { 'EN' => 'Dummy PDF - FI' } }
    details { { 'EN' => 'Test evidence type for test requirement' } }
    providers { [build(:evidence_provider)] }

    initialize_with { new(**attributes) }
  end

  # The question the Greek Data Service Directory asks on the acceptance
  # environment, as captured in `dsd_classification_requise_el_8b3b6a31`.
  factory :evidence_provider_classification do
    id { '1254f10f-406e-4f28-b1ba-d107b93fa264' }
    scheme_id { 'https://sr.acc.oots.tech.ec.europa.eu/codelists/EL/ProjectathonTestCases' }
    type { EvidenceProviderClassification::CODE_LIST }
    value_expression do
      'https://query.cs.acc.oots.tech.ec.europa.eu/codelists/EL/ProjectathonTestCases/8b3b6a31-9b62-48d7-8926-997df4f91bb5'
    end
    descriptions { { 'EN' => 'Projectathon test case', 'EL' => 'Σενάριο Projectathon' } }

    initialize_with { new(**attributes) }
  end

  factory :evidence_requester do
    id { '00000000000002' }
    name { "Ministère de l'enseignement supérieur" }
    jwks_url { 'http://localhost:4000/auth/cles_publiques' }
    delivery_url { 'http://localhost:4000/oots/document' }
    procedure_codes { ProcedureCode::ADMITTED }
    type_id { IdentifierScheme::FRENCH }
    language { 'FR' }

    initialize_with { new(**attributes) }
  end

  factory :evidence_provider do
    identifier { build(:ebms_identity, id: '00000000000003') }
    access_point { build(:access_point) }
    descriptions { { 'FR' => 'Fournisseur de test' } }

    initialize_with { new(**attributes) }
  end
end
