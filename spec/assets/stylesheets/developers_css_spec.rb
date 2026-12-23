require 'rails_helper'

RSpec.describe 'developers.css' do
  let(:stylesheet) { Rails.root.join('app/assets/stylesheets/developers.css').read }
  let(:dsfr) { Rails.application.assets.load_path.find('dsfr.min.css').path.read }

  def highlight_colours = stylesheet.scan(/(?<![-\w])color:\s*([^;]+);/).flatten

  def block_background = stylesheet[/^\.developers-code pre \{[^}]*?background-color:\s*([^;]+);/, 1]

  def colour_of(token_class)
    rules = stylesheet.scan(/^\.developers-code :is\(([^)]*)\) \{([^}]*)\}/)
    _, body = rules.find { |selectors, _| selectors.split(', ').include?(".#{token_class}") }
    body&.[](/(?<![-\w])color:\s*([^;]+);/, 1)
  end

  def token_classes(code, language)
    Nokogiri::HTML.fragment(Rouge::Formatters::HTML.new.format(Rouge::Lexer.find(language).lex(code)))
      .css('span').to_h { [it.text, it['class']] }
  end

  def custom_properties(selector)
    dsfr.scan(/(?:\A|\})#{Regexp.escape(selector)}\{([^}]*)\}/)
      .flat_map { |(body)| body.scan(/(--[\w-]+):([^;]+)/) }.to_h
  end

  def resolve(value, properties)
    value = properties.fetch(Regexp.last_match(1)) while value =~ /\Avar\((--[\w-]+)\)\z/
    value
  end

  def channels(hex)
    hex = hex.delete_prefix('#')
    hex = hex.chars.map { it * 2 }.join if hex.size == 3
    hex.scan(/../).map { it.to_i(16) / 255.0 }
  end

  # WCAG 2.x relative luminance, on which RGAA criterion 3.2 rests.
  def luminance(hex)
    red, green, blue = channels(hex).map { it <= 0.03928 ? it / 12.92 : ((it + 0.055) / 1.055)**2.4 }
    (0.2126 * red) + (0.7152 * green) + (0.0722 * blue)
  end

  def contrast(first, second)
    light, dark = [luminance(first), luminance(second)].sort.reverse
    (light + 0.05) / (dark + 0.05)
  end

  # CA6
  it 'colours the highlighted code with DSFR tokens only' do
    expect(highlight_colours).to contain_exactly(
      'var(--text-mention-grey)', 'var(--text-label-green-emeraude)', 'var(--text-label-purple-glycine)',
      'var(--text-action-high-blue-france)', 'var(--text-action-high-pink-tuile)'
    )
  end

  # CA2
  it 'colours what Rouge tells apart in the blocks: comments, strings, keywords, tags and attributes' do
    javascript = token_classes("// note\nconst key = 'secret'", 'javascript')
    html = token_classes('<a href="/">', 'html')
    shell = token_classes('npx --no oots-france key # note', 'shell')
    classes = [javascript['// note'], javascript['secret'], javascript['const'], html['<a'], html['href='],
               shell['# note']]

    expect(classes.map { colour_of(it) }).to all(be_present)
    expect(classes.first(3).map { colour_of(it) }.uniq.size).to eq(3)
  end

  # CA7
  it 'keeps each colour at 4.5:1 or more on the background of a block, in both themes' do
    light = custom_properties(':root')
    themes = { light:, dark: light.merge(custom_properties(':root[data-fr-theme=dark]')) }

    ratios = themes.flat_map do |theme, properties|
      background = resolve(block_background, properties)
      highlight_colours.map { [theme, it, contrast(resolve(it, properties), background).round(2)] }
    end

    expect(ratios.reject { it.last >= 4.5 }).to be_empty
    expect(ratios.size).to eq(10)
  end
end
