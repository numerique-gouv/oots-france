require 'rails_helper'

RSpec.describe BelgianExampleApplicationForm do
  def form(**fields)
    described_class.new(profession: 'audiologist', street: '1 rue de la Loi', postal_code: '1000', city: 'Bruxelles',
      diploma_source: 'upload', diploma_file: 'diplome.pdf', **fields)
  end

  # OOTS-409 RG9.
  it 'admits the eight professions of the Belgian portal and no other' do
    expect(described_class::PROFESSIONS.map { form(profession: it) }).to all(be_valid)
    expect(form(profession: 'orthoptist')).not_to be_valid
  end

  # OOTS-409 RG10.
  it 'wants a postal code of four digits' do
    expect(form).to be_valid
    expect(form(postal_code: '75001').tap(&:validate).errors[:postal_code])
      .to eq(['Saisissez un code postal à quatre chiffres.'])
  end

  it 'keeps the other messages of the delivered form' do
    expect(form(city: '').tap(&:validate).errors[:city]).to eq(['Saisissez votre ville.'])
  end
end
