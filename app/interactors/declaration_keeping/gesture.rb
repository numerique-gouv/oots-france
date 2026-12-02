module DeclarationKeeping
  # What the console's writes to France's declaration share: each runs in one
  # transaction and leaves the base a declaration a submission can carry
  # whole (chapter 3.6.3 §3.1) — no requirement that nothing names, no
  # evidence type outside every combination.
  class Gesture < ApplicationInteractor
    def call
      ActiveRecord::Base.transaction do
        keep
        Declared::Requirement.unnamed.destroy_all
      end
    rescue CommonServicesError, ConfigurationError => e
      fail_with_error(:common_services_refused, errors: [e.message])
    end

    private

    def catalogue = context.catalogue ||= Directories::RequirementCatalogue.new

    # R-EB-SUB-C012 (FATAL): a requirement France names is « listed in the
    # EvidenceBroker », and enters the base as it is published there (RG16).
    def requirement!(identifier)
      Declared::Requirement.find_by(identifier:) || begin
        published = catalogue.find(identifier)
        fail_with_error(:requirement_unpublished, errors: [identifier]) if published.nil?
        Declared::Requirement.create!(**published.published.except(:registry_object_id))
      end
    end

    # A combination of one evidence type bears its English name, as France
    # names those it publishes through the Commission's tool.
    def single_list(requirement, evidence_type)
      Declared::EvidenceTypeList.create!(
        identifier: uuid.next, names: single_names(evidence_type), country: Declaration::COUNTRY,
        requirement:, evidence_types: [evidence_type],
      )
    end

    def single_names(evidence_type) = evidence_type.titles.slice('EN')

    def declared_requirement = Declared::Requirement.find_by!(identifier: context.requirement)

    def refuse_answered(requirement)
      fail_with_error(:requirement_answered_by_no_match) if requirement.evidence_type_lists.no_match.exists?
    end
  end
end
