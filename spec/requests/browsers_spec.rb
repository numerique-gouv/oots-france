require 'rails_helper'

# Chapter 4.9 §4: « Users shall be able to access the URL using a Web browser
# (user agent) », naming no minimum version.
RSpec.describe 'An old browser' do
  let(:safari12) do
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_14) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/12.0 Safari/605.1.15'
  end

  # CA1
  it 'opens the preview space' do
    preview = create(:preview_session)
    space = preview_address(preview)
    identify_in_preview_space(space)
    get space, headers: { 'User-Agent' => safari12 }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css('input[type=radio]')).to be_present
  end

  it 'opens the home page and the login page of the console' do
    [root_path, new_admin_session_path].each do |path|
      get path, headers: { 'User-Agent' => safari12 }

      expect(response).to have_http_status(:ok)
    end
  end
end
