require 'rails_helper'

# The DSFR's link component wants a link that opens a new window announced in
# its title, which RGAA test 6.1.5 wants to start with the visible text. Every
# such link of a page, rather than the ones a spec happens to know of.
RSpec.describe 'Links that open a new window' do
  def new_window_links = response.parsed_body.css('a[target="_blank"]')

  def expect_each_announced
    expect(new_window_links).not_to be_empty
    new_window_links.each do |link|
      expect(link['title']).to start_with(link.text.squish).and end_with(' - nouvelle fenêtre')
    end
  end

  it 'announces each one on the front page' do
    get root_path

    expect_each_announced
  end

  it 'announces each one on the login page' do
    get new_admin_session_path

    expect_each_announced
  end

  describe 'in the journal' do
    before { sign_in_as_administrator }

    it 'announces each one on the listing' do
      get admin_journal_root_path

      expect_each_announced
    end

    it 'announces each one on the page of an event' do
      event = create(:audit_event, event_type: 'error_received', edm_error_code: 'EDM:ERR:0005',
        preview_location: 'https://ap.example/preview')

      get admin_journal_event_path(event)

      expect_each_announced
    end
  end
end
