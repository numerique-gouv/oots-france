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

  it 'takes the current loader, at the address of the deployment' do
    allow(Settings).to receive(:oots_france_url).and_return('https://oots.exemple.fr')

    expect(guide.loader_address('js')).to eq('https://oots.exemple.fr/card/v1.0.8/loader.js')
    expect(guide.loader_integrity('css')).to eq(Card::LoaderEndpoint.integrity('v1.0.8', 'css'))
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
      ['common_services_refused', 502],
    ])
  end
end
