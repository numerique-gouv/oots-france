require 'rails_helper'

RSpec.describe DeveloperGuide do
  subject(:guide) { described_class.new }

  # CA5: the image leaves `kits/` out, so the guide shows copies; each is a
  # piece of an example server the kit's CI runs, word for word.
  it 'shows only excerpts of the example servers the CI of the kit plays' do
    servers = Rails.root.glob('kits/node/examples/*/server.js').map(&:read)
    excerpts = described_class::EXCERPTS.glob('*.js')

    expect(excerpts.size).to eq(8)
    expect(excerpts.reject { |excerpt| servers.any? { it.include?(excerpt.read) } }).to be_empty
  end

  it 'installs the kit as its README does' do
    readme = Rails.root.join('kits/node/README.md').read

    expect(described_class::KIT_INSTALLATION.lines(chomp: true)).to all(satisfy { readme.include?(it) })
  end

  # CA7 of OOTS-496: every name the excerpts of a section use, that their
  # server defines and none of them does, has its sentence in both languages;
  # the section of the kit leaves out those the section of the server explains.
  it 'explains each name the excerpts of a section use without defining it, and only those' do
    definitions = ->(code) { code.scan(/^(?:const|let|class|(?:async )?function) (\w+)/).flatten }
    { server: %w[bare_ without-the-kit], kit: %w[kit_ with-the-kit] }.each do |section, (prefix, example)|
      excerpts = described_class::EXCERPTS.glob("#{prefix}*.js").map(&:read).join.gsub(%r{^\s*(//|import ).*$}, '')
      server = Rails.root.join("kits/node/examples/#{example}/server.js").read
      used = definitions.call(server) - definitions.call(excerpts) - (section == :kit ? guide.names(:server) : [])

      expect(guide.names(section)).to match_array(used.select { excerpts.match?(/\b#{it}\b/) })
      guide.names(section).product(I18n.available_locales).each do |name, locale|
        expect(I18n.t("developers.integrations.show.#{section}.names.#{name.underscore}_html", locale:))
          .to include("<code>#{name}</code>")
      end
    end
  end

  it 'takes the current loader, at the address of the deployment' do
    allow(Settings).to receive(:oots_france_url).and_return('https://oots.exemple.fr')

    expect(guide.loader_address('js')).to eq('https://oots.exemple.fr/card/v1.1.0/loader.js')
    expect(guide.loader_integrity('css')).to eq(Card::LoaderEndpoint.integrity('v1.1.0', 'css'))
  end

  it 'names only routes the application serves, each with its sentence in both languages' do
    described_class::ROUTES.each do |route, call|
      verb, path = call.split
      expect { Rails.application.routes.recognize_path(path.sub('{exchange}', 'e'), method: verb) }.not_to raise_error
      I18n.available_locales.each { |locale| expect(I18n.exists?("developers.routes.#{route}", locale)).to be(true) }
    end
  end

  it 'gives each refusal it names the code and the status the contract renders it with' do
    expect(guide.refusals).to eq([
      ['invalid_token', 401], ['unknown_requester', 403], ['procedure_not_registered', 403],
      ['exemption_not_declared', 422], ['unknown_evidence_type', 422], ['evidence_erased', 410],
      ['requester_keys_unreachable', 502], ['common_services_refused', 502],
    ])
  end
end
