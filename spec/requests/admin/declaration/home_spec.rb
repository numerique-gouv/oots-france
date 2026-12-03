require 'rails_helper'

RSpec.describe 'Admin::Declaration::Home' do
  describe 'GET /admin/declaration' do
    before { sign_in }

    it 'leads to the list of European requirements, under the subtitle it was given' do
      get admin_declaration_root_path

      expect(response).to have_http_status(:ok)
      tile = response.parsed_body.css('.fr-tile').first
      expect(tile.css('a').pluck('href')).to eq([admin_declaration_requirements_path])
      expect(tile.text).to include('Exigences européennes',
        'Et les justificatifs français qui sont déclarés pour leur correspondre')
    end

    # The procedures have no page yet: their tile says what will be there, and
    # leads nowhere.
    it 'shows the procedures beside it, without a link' do
      get admin_declaration_root_path

      tiles = response.parsed_body.css('.fr-tile')
      expect(tiles.size).to eq(2)
      expect(tiles.last.text).to include('Démarches françaises')
      expect(tiles.last.css('a')).to be_empty
    end

    it 'hangs from the console, with nothing between the heading and the tiles' do
      get admin_declaration_root_path

      expect(response.parsed_body.css('.fr-breadcrumb__link').map { |crumb| crumb.text.strip })
        .to eq(['Administration', 'Déclaration française'])
      expect(response.parsed_body.css('main h1 + .fr-grid-row')).not_to be_empty
    end

    it 'stands in English when English was chosen' do
      cookies[:locale] = 'en'
      get admin_declaration_root_path

      expect(response.parsed_body.css('h1').text).to include('French declaration')
      expect(response.parsed_body.css('.fr-tile').text).to include('European requirements', 'French procedures')
    end
  end

  describe 'GET /admin/declaration without a session' do
    it 'sends the visitor to the login page' do
      get admin_declaration_root_path

      expect(response).to redirect_to(new_admin_session_path)
    end
  end
end
