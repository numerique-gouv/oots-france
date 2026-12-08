require 'rails_helper'

RSpec.describe Card::ResolutionClient do
  it 'asks the resolution of the contract over HTTP, vouched as the card' do
    stub_resolution

    described_class.new.fetch(procedure_code: 'T1', country_code: 'FR', answers: { 'type' => { 'q' => 'v' } })

    expect(a_request(:get, %r{/api/v1/resolution}).with do |request|
      Card::ResolutionVoucher.valid?(request.headers[Card::ResolutionVoucher::HEADER]) &&
        CGI.unescape(request.uri.query).include?('classificationFournisseur[type][q]=v')
    end).to have_been_made
  end
end
