# It submits nothing, hence no `fr-search-bar`, which the DSFR builds around a
# submit button — one here would be a control that does nothing.
class SearchFieldComponent < ViewComponent::Base
  def initialize(label:, id:, entries:, tally: nil, empty: nil, choice: nil, wide: false)
    @label = label
    @id = id
    @entries = entries
    @tally = tally
    @empty = empty
    @choice = choice
    @wide = wide
    super()
  end

  attr_reader :label, :id, :choice, :wide

  # The label doubles as the placeholder: a field whose only label is that
  # placeholder has none left the moment someone types into it.
  def field
    tag.input(class: 'fr-input', type: 'search', id:, autocomplete: 'off', placeholder: label,
      data: { controller: 'filter', action: 'input->filter#apply keydown.enter->filter#hold', filter_entries_value: @entries,
              filter_tally_value: @tally, filter_empty_value: @empty, filter_choice_value: choice && "##{choice[:id]}" })
  end

  def choice_field
    tag.select(class: 'fr-select', id: choice[:id]) do
      options_for_select([[choice[:all], '']] + choice[:options])
    end
  end
end
