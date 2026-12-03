require 'rails_helper'

RSpec.describe DeclarationBreadcrumbsComponent, type: :component do
  it 'starts the trail where the whole section does' do
    render_inline(described_class.new(trail: [['Exigences européennes', nil]]))

    expect(page.all('.fr-breadcrumb__link').map(&:text))
      .to eq(['Administration', 'Déclaration française', 'Exigences européennes'])
    expect(page).to have_css(".fr-breadcrumb__link[href='/admin/declaration']", text: 'Déclaration française')
  end
end
