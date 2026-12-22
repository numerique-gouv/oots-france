# A field that chooses one value among many by typing part of its name: a text
# field, a list that narrows under it, and a hidden field that the form sends.
# The DSFR has no such component, and its `fr-select` cannot be searched — the
# reason `combobox_controller.js` exists. The roles and keys are those of the
# WAI-ARIA « combobox » pattern (https://www.w3.org/WAI/ARIA/apg/patterns/combobox/).
class ComboboxComponent < ViewComponent::Base
  # `code`, set, is shown in bold before the name, which may then be absent.
  # `label` is what the field shows once the option is chosen and what typing
  # is matched against, the name failing that.
  Option = Data.define(:value, :name, :lang, :code, :label) do
    def initialize(value:, name:, lang: nil, code: nil, label: nil) = super(value:, name:, lang:, code:, label: label || name)
  end

  # `toggle` names the button opening the whole list, `list` the list, and
  # `empty` is said when nothing matches what is typed. `hint` is said under
  # the label.
  def initialize(id:, name:, label:, options:, placeholder:, toggle:, list:, empty:, selected: nil, errors: [], hint: nil)
    @id = id
    @name = name
    @label = label
    @hint = hint
    @options = options
    @texts = { placeholder:, toggle:, list:, empty: }
    # A value no longer among the options shows nothing chosen; the form says
    # why under the field.
    @selected_option = options.find { |option| option.value == selected }
    @errors = errors
    super()
  end

  attr_reader :id, :name, :label, :hint, :options, :texts, :selected_option, :errors

  def list_id = "#{id}-list"

  def option_id(index) = "#{id}-option-#{index}"

  def option_content(option)
    return option.name unless option.code

    safe_join([tag.span(option.code, class: 'combobox__code'), (tag.span(option.name) if option.name)].compact)
  end
end
