module PortalResolution
  # The requirements of the procedure, through the façade a request goes
  # through, and only the one `requirement_id` names when it names one.
  class FetchRequirements < ApplicationInteractor
    def call
      context.requirements = restricted(common_services.procedure_requirements(context.procedure_code))
    rescue ProcedureCodeNotFound => e
      fail_with_error(:unknown_procedure, errors: [e.message])
    rescue InvalidDirectoryEntry => e
      fail_with_error(:invalid_directory_entry, errors: [e.message])
    rescue CommonServicesError => e
      fail_with_error(:common_services_refused, errors: [e.message])
    end

    private

    def restricted(requirements)
      asked = context.requirement_id
      return requirements if asked.blank?

      kept = requirements.select { |requirement| requirement.id == asked }
      return kept if kept.any?

      fail_with_error(:unknown_requirement, errors: [
        I18n.t('interactors.portal_resolution.fetch_requirements.not_in_procedure',
          requirement: asked, procedure: context.procedure_code),
      ])
    end

    def common_services = context.common_services ||= Directories::CommonServices.new
  end
end
