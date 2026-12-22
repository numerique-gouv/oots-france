require 'rails_helper'

RSpec.describe ComboboxComponent, type: :component do
  def render_field(**overrides)
    render_inline(described_class.new(id: 'choix', name: 'form[choice]', label: 'Justificatif *',
      options: [described_class::Option.new(value: 'a', name: 'Alpha', lang: 'en'), described_class::Option.new(value: 'b', name: 'Beta')],
      placeholder: 'Rechercher', toggle: 'Tout afficher', list: 'Justificatifs', empty: 'Aucun', **overrides))
  end

  it 'sends the value chosen through a hidden field, the text typed being sent under no name' do
    render_field(selected: 'b')

    expect(page).to have_css('input[type="hidden"][name="form[choice]"][value="b"]', visible: :all)
    expect(page).to have_css('input#choix[role="combobox"][value="Beta"][aria-controls="choix-list"]')
    expect(page).to have_no_css('input#choix[name]')
  end

  it 'lists every option, marking the one chosen and the language of its name' do
    render_field(selected: 'a')

    options = page.all('[role="option"]', visible: :all)
    expect(options.pluck('data-value')).to eq(%w[a b])
    expect(options.pluck('aria-selected')).to eq(%w[true false])
    expect(page).to have_css('[role="option"][lang="en"]', text: 'Alpha', visible: :all)
  end

  it 'names the button and the list' do
    render_field

    expect(page).to have_css('button[aria-label="Tout afficher"]')
    expect(page).to have_css('[role="listbox"][aria-label="Justificatifs"]#choix-list', visible: :all)
  end

  it 'says what was refused under the field' do
    render_field(errors: ['Justificatif est à choisir'])

    expect(page).to have_css('.fr-select-group--error .fr-error-text', text: 'Justificatif est à choisir')
  end
end
