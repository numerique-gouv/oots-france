# The error state the DSFR gives a field of a console form: the group marked,
# the field `aria-invalid`, and its messages under it in a `fr-messages-group`
# the field's `aria-describedby` names — the shape the DSFR's input component
# documents. The alert of `admin/_erreurs` still sums them up above the form.
#
# Each message is the alert's own sentence, so that both places say the same.
# A `hint` goes in the same group, as a neutral message, rather than in the
# label: a label taller than its neighbours' would lower its field below theirs
# in a row aligned on top.
module FieldErrorsHelper
  # `group` is the DSFR block the field sits in — `fr-input-group`,
  # `fr-select-group` — whose modifier marks the error.
  def field_group_class(group, errors, attribute)
    errors.include?(attribute) ? "#{group} #{group}--error" : group
  end

  def field_error_attributes(errors, attribute, hint: nil)
    invalid = errors.include?(attribute)
    return {} unless invalid || hint

    { aria: { invalid: (true if invalid), describedby: field_messages_id(attribute) }.compact }
  end

  def field_error_messages(errors, attribute, hint: nil)
    return unless errors.include?(attribute) || hint

    tag.div class: 'fr-messages-group', id: field_messages_id(attribute), aria: { live: 'polite' } do
      safe_join([(tag.p(hint, class: 'fr-message') if hint), *error_messages(errors, attribute)].compact)
    end
  end

  private

  def error_messages(errors, attribute)
    errors.full_messages_for(attribute).map { |message| tag.p("#{message}.", class: 'fr-message fr-message--error') }
  end

  def field_messages_id(attribute) = "#{attribute}-messages"
end
