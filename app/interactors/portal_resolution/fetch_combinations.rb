module PortalResolution
  # The combinations the country publishes for each requirement, by requirement
  # identifier: every Evidence Type List carrying a type, each once — chapter
  # 3.2.2 §2.3 has the user choose among them. A requirement the country
  # publishes nothing for keeps an empty list.
  class FetchCombinations < ApplicationInteractor
    def call
      context.combinations = context.requirements.to_h do |requirement|
        [requirement.id, EvidenceTypeList.combinations(lists_for(requirement))]
      end
    rescue RequirementNotFound => e
      fail_with_error(:unknown_requirement, errors: [e.message])
    rescue CommonServicesError => e
      fail_with_error(:common_services_refused, errors: [e.message])
    end

    private

    def lists_for(requirement) = common_services.evidence_type_lists(requirement.id, context.country_code)

    def common_services = context.common_services ||= Directories::CommonServices.new
  end
end
