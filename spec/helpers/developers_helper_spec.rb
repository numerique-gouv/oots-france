require 'rails_helper'

RSpec.describe DevelopersHelper do
  def highlighted(code, language) = Nokogiri::HTML.fragment(helper.highlighted_code(code, language))

  def classes_of(fragment, text) = fragment.css('span').select { it.text == text }.map { it['class'] }

  describe '#highlighted_code' do
    it 'gives a shell comment the class of comments' do
      fragment = highlighted('npx --no oots-france key   # écrit la clé', :shell)

      expect(fragment.at_css('span:last-child')['class']).to eq('c')
      expect(fragment.text).to eq('npx --no oots-france key   # écrit la clé')
    end

    it 'gives a JavaScript comment, string and keyword three different classes' do
      fragment = highlighted("// la clé\nconst key = 'secret';", :javascript)

      comment, keyword, string = classes_of(fragment, '// la clé') + classes_of(fragment, 'const') +
                                 classes_of(fragment, 'secret')
      expect([comment, keyword, string]).to eq(%w[c1 kd s1])
    end

    it 'colours an HTML tag and its attribute, and keeps them as text' do
      code = %(<noscript><a href="/?a=1&b=2">ici</a></noscript>)
      fragment = highlighted(code, :html)

      expect(fragment.css('span.nt').map(&:text).join).to include('<noscript>', '<a', '</noscript>')
      expect(classes_of(fragment, 'href=')).to eq(%w[na])
      expect(fragment.text).to eq(code)
      expect(fragment.css('noscript, a')).to be_empty
    end

    it 'renders a language it does not know as escaped text, uncoloured' do
      rendered = helper.highlighted_code('<b>gras</b> & co', :'oots-unknown')

      expect(ERB::Util.html_escape(rendered)).to eq('&lt;b&gt;gras&lt;/b&gt; &amp; co')
    end

    it 'puts out nothing but spans with a class' do
      fragment = highlighted(DeveloperGuide.new.page_example, :html)

      expect(fragment.css('*').map(&:name).uniq).to eq(%w[span])
      expect(fragment.css('*').flat_map { it.attributes.keys }.uniq).to eq(%w[class])
    end
  end
end
