require 'rails_helper'

RSpec.describe DirectoryQueryComponent, type: :component do
  it 'shows the query the page read the answer of' do
    render_inline(described_class.new(query: :requirements, accept_version: 'oots-cs:v2.0',
      parameters: { 'procedure-id' => '00', 'country-code' => 'FR' }))

    expect(page).to have_css('code', text: EvidenceBrokerClient::REQUIREMENTS_QUERY)
    expect(page).to have_css('code', text: 'procedure-id')
    expect(page).to have_css('code', text: '00')
  end

  # A parameter the query did not carry is not one carried empty: showing it
  # would put in the reader's hands a query that was never sent.
  it 'leaves out a parameter that was not sent' do
    render_inline(described_class.new(query: :data_services, accept_version: 'oots-cs:v2.0', parameters: { 'country-code' => nil }))

    expect(page).to have_no_text('country-code')
  end

  # Forty characters of Semantic Repository URL say nothing to a reader
  # arriving on the page, and everything to one checking what it read.
  it 'shows the identifiers the answer turns on' do
    render_inline(described_class.new(query: :data_services, accept_version: 'oots-cs:v2.0',
      identifiers: { requirement: 'https://sr.acc.oots.tech.ec.europa.eu/x' }))

    expect(page).to have_text('Exigence')
    expect(page).to have_css('code', text: 'https://sr.acc.oots.tech.ec.europa.eu/x')
  end

  it 'says nothing of identifiers when the page turns on none' do
    render_inline(described_class.new(query: :data_services, accept_version: 'oots-cs:v2.0'))

    expect(page).to have_no_text('Identifiants')
  end

  # Chapter 3.6.2 §2.6 carries the version in a header, which the reader sees
  # after the parameters, as the query sent it.
  it 'ends with the version of the interface the answer came in' do
    render_inline(described_class.new(query: :data_services, accept_version: 'oots-cs:v1.2',
      parameters: { 'country-code' => 'IT' }))

    expect(page.all('code').map(&:text).last(2)).to eq(['Accept-Version', 'oots-cs:v1.2'])
  end

  # The identifiers travel as symbols from five templates: nothing static ties
  # those call sites to the wordings this component says.
  it 'says every identifier its callers name' do
    named = Dir['app/views/**/*.erb']
      .flat_map { |path| File.read(path).scan(/identifiers: \{([^}]*)\}/m) }
      .flatten.flat_map { |group| group.scan(/(\w+):/) }.flatten.uniq

    expect_said(named.map { |identifier| "components.directory_query.identifiers.#{identifier}" })
  end

  # A page joining several instances says what it asked each, and where.
  it 'puts one block per instance, each with its address, parameters and version' do
    render_inline(described_class.new(query: :requirements, asked: [
      described_class::Asked.new(address: 'https://query.cs.acc.oots.tech.ec.europa.eu/eb/', accept_version: 'oots-cs:v2.0'),
      described_class::Asked.new(address: 'https://pre.servizisdg.gov.it/eb/', accept_version: 'oots-cs:v1.2',
        parameters: { 'country-code' => 'IT' }),
    ]))

    blocks = page.all('.fr-accordion p').map { |block| block.text.squish }
    expect(blocks.size).to eq(2)
    expect(blocks.first).to include('https://query.cs.acc.oots.tech.ec.europa.eu/eb/', 'oots-cs:v2.0')
    expect(blocks.last).to include('https://pre.servizisdg.gov.it/eb/', 'country-code = IT', 'oots-cs:v1.2')
  end
end
