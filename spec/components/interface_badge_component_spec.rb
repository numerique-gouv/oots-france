require 'rails_helper'

RSpec.describe InterfaceBadgeComponent, type: :component do
  it 'names the fallback interface an answer came in' do
    render_inline(described_class.new(version: 'oots-cs:v1.2'))

    expect(page).to have_css('p.fr-badge.fr-badge--sm.fr-badge--info.fr-badge--no-icon', exact_text: 'Common Services 1.2')
  end

  it 'names the interface asked first as well' do
    render_inline(described_class.new(version: CommonServicesSpecification::IDENTIFIER))

    expect(page).to have_css('p.fr-badge.fr-badge--no-icon', exact_text: 'Common Services 2.0')
  end
end
