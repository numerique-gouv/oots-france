module ProviderSpaceHelper
  def spaced_siret(siret) = siret.to_s.sub(/\A(\d{3})(\d{3})(\d{3})(\d{5})\z/, '\1 \2 \3 \4')

  def refusals(record, attribute)
    record.errors.where(attribute).map do |error|
      t("provider_space.connections.edit.refusals.#{attribute}.#{error.type}", **error.options.slice(:origins),
        default: error.full_message)
    end
  end

  # The messages the registration copies from its procedures are left out, each procedure counted
  # once.
  def refused_fields(registration)
    own = registration.errors.attribute_names.reject { |name| name.to_s.start_with?('procedures') }

    own.size + registration.procedures.count { |procedure| procedure.errors.any? }
  end
end
