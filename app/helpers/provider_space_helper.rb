module ProviderSpaceHelper
  # Grouped as INSEE writes it, the SIREN then the establishment's number, so
  # that an agent reads at a glance which organisation ProConnect tied them to.
  def spaced_siret(siret) = siret.to_s.sub(/\A(\d{3})(\d{3})(\d{3})(\d{5})\z/, '\1 \2 \3 \4')

  # What the space says of each refusal of a field, written for the agent rather
  # than for the operator who reads the registration's own messages in a
  # console.
  def refusals(record, attribute)
    record.errors.where(attribute).map do |error|
      t("provider_space.connections.edit.refusals.#{attribute}.#{error.type}", **error.options.slice(:origins),
        default: error.full_message)
    end
  end

  # The fields the alert counts: those of the registration, and the legal basis
  # of each procedure, the messages the registration copies from its
  # procedures left out.
  def refused_fields(registration)
    own = registration.errors.attribute_names.reject { |name| name.to_s.start_with?('procedures') }

    own.size + registration.procedures.count { |procedure| procedure.errors.any? }
  end
end
