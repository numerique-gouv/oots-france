module DeclarationKeeping
  # A new evidence type meeting requirements alone, declared in one go: the
  # type under a classification France gives it, its data service at the
  # provider and access point France declares, and one combination of that
  # type alone per requirement chosen.
  #
  # `attributes` are those of `FrenchDeclaration::EvidenceTypeForm#attributes`.
  class DeclareEvidenceType < Gesture
    private

    def keep
      service_parties = parties
      evidence_type = Declared::EvidenceType.create!(classification:, **wording, distributions: [])
      declare_service(evidence_type, service_parties)
      attributes[:requirements].each { |identifier| answer(requirement!(identifier), evidence_type) }
      context.evidence_type = evidence_type
    end

    def declare_service(evidence_type, service_parties)
      Declared::DataService.create!(
        identifier: uuid.next, evidence_type:, **wording, **service_parties,
        distributions: Declared::DataService.distributions_for(attributes[:formats]), level_of_assurance: attributes[:level_of_assurance],
      )
    end

    def answer(requirement, evidence_type)
      refuse_answered(requirement)
      single_list(requirement, evidence_type)
    end

    def attributes = context.attributes

    # The structured distributions of the type stay empty: without a data
    # model, R-EB-SUB-C049 (FATAL) would refuse each one (RG9).
    def wording = attributes.slice(:titles, :descriptions).transform_values(&:compact_blank)

    # R-EB-SUB-C001 (FATAL): `https://sr(.<environment>)?.oots.tech.ec.europa.eu/evidencetypeclassifications/<country>/<uuid>`,
    # the environment's midfix absent in production alone.
    def classification
      environment = Settings.common_services_environment
      host = environment == 'prod' ? 'sr' : "sr.#{environment}"

      "https://#{host}.oots.tech.ec.europa.eu/evidencetypeclassifications/#{Declaration::COUNTRY}/#{uuid.next}"
    end

    # The submission names one access point per provider (chapter 3.1.6
    # §6.4): a new data service takes the only ones the base holds, and
    # refuses to choose between several.
    def parties
      providers = Declared::EvidenceProvider.all.to_a
      access_services = Declared::AccessService.all.to_a
      fail_with_error(:declaration_parties_ambiguous) unless providers.one? && access_services.one?

      { evidence_provider: providers.first, access_service: access_services.first }
    end
  end
end
