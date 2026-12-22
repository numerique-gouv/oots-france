# A search box that narrows a listing already on the page, in the browser.
#
# It submits nothing: `filter_controller.js` reads the values below and hides
# what does not match, and holds back the Enter that would send a form around
# the field. Hence no `fr-search-bar`, which the DSFR builds around a
# submit button — one here would be a control that does nothing.
#
# The caller gives CSS selectors rather than the elements themselves: what is
# narrowed, what tallies it and what is said when nothing is left are three
# parts of a page, and a component that reached into them would have to know
# how that page is built.
class SearchFieldComponent < ViewComponent::Base
  # `choice` adds a list beside the field, which keeps only the entries whose
  # `data-filter-keys` name the value chosen: `{ id:, label:, all:, options: }`,
  # the options as `[text, value]` pairs. The two narrow together. `wide`
  # spans the field across its container, a frame that holds what it narrows.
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
