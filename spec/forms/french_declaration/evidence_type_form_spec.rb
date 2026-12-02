require 'rails_helper'

RSpec.describe FrenchDeclaration::EvidenceTypeForm do
  def form(**overrides)
    described_class.new(title_en: 'Birth certificate', formats: ['application/pdf'], level_of_assurance: 'Substantial', **overrides)
  end

  it 'accepts a PDF beside a structured format' do
    expect(form(formats: %w[application/json application/pdf])).to be_valid
  end

  it 'refuses a structured format alone, naming the rule (R-DSD-SUB_RF-C038 and C040)' do
    refused = form(formats: %w[application/xml application/json])

    expect(refused).not_to be_valid
    expect(refused.errors[:formats].join).to include('R-DSD-SUB_RF-C038, R-DSD-SUB_RF-C040')
  end

  it 'refuses a format outside OOTSMediaTypes' do
    expect(form(formats: ['text/plain'])).not_to be_valid
  end

  it 'keeps a description of 512 characters and refuses 513' do
    expect(form(description_fr: 'a' * 512)).to be_valid
    expect(form(description_fr: 'a' * 513)).not_to be_valid
  end

  it 'gives the wordings in English and French, a blank one standing for one to remove' do
    expect(form(title_fr: '').to_declared).to include(titles: { 'EN' => 'Birth certificate', 'FR' => '' })
  end
end
