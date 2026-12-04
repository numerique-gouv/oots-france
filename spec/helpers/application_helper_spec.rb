require 'rails_helper'

RSpec.describe ApplicationHelper do
  describe '#abbreviated_identifier' do
    it 'keeps the tail, which is what one compares between two rows' do
      expect(helper.abbreviated_identifier('e0a6a5b7-6b2e-4b9c-9a63-8f0c6d3a1b01')).to eq('…3a1b01')
    end

    # An event may name no exchange at all — a refusal pronounced before one was
    # opened — and the callers should not each have to remember it.
    it 'says nothing of a value there is none of' do
      expect(helper.abbreviated_identifier(nil)).to eq('…')
    end

    it 'leaves alone what is already shorter than the tail' do
      expect(helper.abbreviated_identifier('ab')).to eq('…ab')
    end
  end

  describe '#new_window_link' do
    def link(html) = Nokogiri::HTML.fragment(html).at('a')

    it 'announces the new window after the visible text, which the title starts with' do
      anchor = link(helper.new_window_link('Code source', 'https://example.org'))

      expect(anchor.to_h).to include('target' => '_blank', 'rel' => 'noopener', 'title' => 'Code source - nouvelle fenêtre')
    end

    it 'says more of the destination when asked, still before the announcement' do
      anchor = link(helper.new_window_link('R-1', 'https://example.org', announced: 'R-1 (une règle)'))

      expect(anchor['title']).to eq('R-1 (une règle) - nouvelle fenêtre')
    end

    it 'announces it in English on a page read in English' do
      anchor = link(I18n.with_locale(:en) { helper.new_window_link('Source code', 'https://example.org') })

      expect(anchor['title']).to eq('Source code - new window')
    end
  end

  describe '#external_link' do
    it 'announces the new window after the address it shows' do
      anchor = Nokogiri::HTML.fragment(helper.external_link('https://ap.example/preview')).at('a')

      expect(anchor['title']).to eq('https://ap.example/preview - nouvelle fenêtre')
    end
  end
end
