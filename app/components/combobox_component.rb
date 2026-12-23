# The DSFR has no such component, and its `fr-select` cannot be searched. The
# roles and keys are those of the WAI-ARIA « combobox » pattern
# (https://www.w3.org/WAI/ARIA/apg/patterns/combobox/).
class ComboboxComponent < ViewComponent::Base
  Option = Data.define(:value, :name, :lang, :code, :label) do
    def initialize(value:, name:, lang: nil, code: nil, label: nil) = super(value:, name:, lang:, code:, label: label || name)
  end

  def initialize(id:, name:, label:, options:, placeholder:, toggle:, list:, empty:, selected: nil, errors: [], hint: nil)
    @id = id
    @name = name
    @label = label
    @hint = hint
    @options = options
    @texts = { placeholder:, toggle:, list:, empty: }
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
