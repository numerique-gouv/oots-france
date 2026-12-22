# A field that chooses one value among many by typing part of its name: a text
# field, a list that narrows under it, and a hidden field that the form sends.
# The DSFR has no such component, and its `fr-select` cannot be searched — the
# reason `combobox_controller.js` exists. The roles and keys are those of the
# WAI-ARIA « combobox » pattern (https://www.w3.org/WAI/ARIA/apg/patterns/combobox/).
class ComboboxComponent < ViewComponent::Base
  Option = Data.define(:value, :name, :lang) do
    def initialize(value:, name:, lang: nil) = super
  end

  # `toggle` names the button opening the whole list, `list` the list, and
  # `empty` is said when nothing matches what is typed.
  def initialize(id:, name:, label:, options:, placeholder:, toggle:, list:, empty:, selected: nil, errors: [])
    @id = id
    @name = name
    @label = label
    @options = options
    @texts = { placeholder:, toggle:, list:, empty: }
    # A value no longer among the options shows nothing chosen; the form says
    # why under the field.
    @selected_option = options.find { |option| option.value == selected }
    @errors = errors
    super()
  end

  attr_reader :id, :name, :label, :options, :texts, :selected_option, :errors

  def list_id = "#{id}-list"

  def option_id(index) = "#{id}-option-#{index}"
end
