require 'rails_helper'

RSpec.describe EvidenceTypeForm do
  # The attributes a form refuses, once validated.
  def errors_of(form) = form.tap(&:valid?).errors.attribute_names

  def form(published: [], **overrides)
    described_class.new(published:, title_en: 'Birth certificate', formats: ['application/pdf'], level_of_assurance: 'Substantial', **overrides)
  end

  let(:modelled_json) { [{ 'format' => 'application/json', 'languages' => [], 'conforms_to' => 'https://sr.oots.tech.ec.europa.eu/datamodels/x' }] }

  it 'refuses a missing English name, a description of 513 characters, no format and no level of assurance' do
    refused = form(title_en: '', description_en: 'a' * 513, formats: [], level_of_assurance: '')

    expect(refused).not_to be_valid
    expect(refused.errors.attribute_names).to contain_exactly(:title_en, :description_en, :formats, :level_of_assurance)
  end

  it 'keeps a description of 512 characters' do
    expect(form(description_fr: 'a' * 512)).to be_valid
  end

  it 'refuses a structured format alone, naming the rule (R-DSD-SUB_RF-C040)' do
    refused = form(formats: ['application/json'])

    expect(refused).not_to be_valid
    expect(refused.errors[:formats].join).to include('R-DSD-SUB_RF-C040')
  end

  it 'accepts a PDF beside it' do
    expect(form(formats: %w[application/json application/pdf])).to be_valid
  end

  it 'accepts a structured format alone where the service already publishes its data model' do
    expect(form(published: modelled_json, formats: ['application/json'])).to be_valid
  end

  it 'refuses to withdraw a format published with a data model' do
    refused = form(published: modelled_json, formats: ['application/pdf'])

    expect(refused).not_to be_valid
    expect(refused.errors[:formats].join).to include('application/json', 'modèle de données')
  end

  it 'refuses a format outside OOTSMediaTypes' do
    expect(form(formats: ['text/plain'])).not_to be_valid
  end

  it 'gives the wording a revision applies, a blank one standing for one to remove' do
    expect(form(title_fr: '').wording).to include(titles: { 'EN' => 'Birth certificate', 'FR' => '' }, formats: ['application/pdf'])
  end

  # OOTS-488.
  context 'when a published type is offered' do
    let(:offered) { { 'https://sr/FR/test' => 'FR - Test Evidence Type' } }

    it 'refuses no type chosen, or one not offered, and asks for nothing typed' do
      [nil, 'https://sr/FR/other'].each do |reused|
        refused = described_class.new(offered:, choice: 'reuse', reused:)

        expect(refused).not_to be_valid
        expect(refused.errors.attribute_names).to eq([:reused])
      end
    end

    it 'gives the type chosen and its name, and no wording' do
      form = described_class.new(offered:, choice: 'reuse', reused: 'https://sr/FR/test')

      expect(form).to have_attributes(reused_type: 'https://sr/FR/test', reused_name: 'FR - Test Evidence Type', wording: {})
    end

    it 'refuses a choice it does not know, and taking up where nothing is offered' do
      expect(errors_of(described_class.new(offered:, choice: 'other'))).to include(:choice)
      expect(errors_of(described_class.new(choice: 'reuse', reused: 'https://sr/FR/test'))).to eq([:reused])
    end

    it 'checks what is typed when a new type is chosen' do
      expect(described_class.new(offered:, choice: 'create', reused: 'https://sr/FR/test')).not_to be_valid
      expect(form(offered:, choice: 'create').wording).to include(titles: include('EN' => 'Birth certificate'))
    end
  end
end
