require 'rails_helper'

RSpec.describe ContractParameters do
  let(:requirement) { 'https://sr.oots.tech.ec.europa.eu/requirements/11111111-1111-1111-1111-111111111111' }
  let(:asked) { { procedureCode: 'T1', countryCode: 'de' } }

  it 'upcases the country, and reads nothing but a text' do
    expect(checked.country_code).to eq('DE')
    expect(checked(countryCode: %w[DE]).country_code).to be_nil
  end

  describe 'the texts' do
    it 'admits a text, or nothing' do
      expect(checked(requirementId: requirement).texts_refusal).to be_nil
    end

    it 'refuses a list or an object, naming each' do
      refusal = checked(procedureCode: %w[T1 T2], requirementId: { 'a' => 'b' }).texts_refusal

      expect(refusal).to have_attributes(key: :parameter_invalid, reason: 'Doit être une chaîne : procedureCode, requirementId')
    end
  end

  describe 'the procedure and the country' do
    it 'admits both' do
      expect(checked.missing_refusal).to be_nil
    end

    it 'refuses either absent or blank, naming each' do
      refusal = checked(procedureCode: nil, countryCode: '').missing_refusal

      expect(refusal).to have_attributes(key: :parameter_missing, reason: 'Paramètre manquant : procedureCode, countryCode')
    end
  end

  describe 'the country' do
    it 'admits the code of a country, whatever its case' do
      expect(checked.country_refusal).to be_nil
    end

    it 'refuses a code no country carries' do
      expect(checked(countryCode: 'ZZ').country_refusal)
        .to have_attributes(key: :unknown_country, reason: "Le code pays « ZZ » n'est le code d'aucun pays.")
    end
  end

  describe 'the specification' do
    it 'admits a line France speaks, or none' do
      expect(checked.specification_refusal).to be_nil
      expect(checked(specification: 'oots-edm:v1.2').specification_refusal).to be_nil
    end

    it 'refuses a line France does not speak' do
      expect(checked(specification: 'oots-edm:v1.0').specification_refusal)
        .to have_attributes(key: :specification_invalid, reason: /oots-edm:v2.0/)
    end
  end

  describe 'a requirement outside its procedure' do
    it 'admits a requirement under an admitted procedure code, 00 included' do
      %w[T1 00].each do |code|
        expect(outside(procedureCode: code, requirementId: requirement).outside_procedure_refusal).to be_nil
      end
    end

    it 'refuses it without the requirement it is about' do
      expect(outside.outside_procedure_refusal).to have_attributes(key: :parameter_missing,
        reason: 'Une exigence demandée hors de sa démarche doit être nommée en requirementId')
    end

    it 'refuses a procedure code R-EDM-REQ-C003 does not admit' do
      expect(outside(procedureCode: 'ZZ9', requirementId: requirement).outside_procedure_refusal).to have_attributes(
        key: :unknown_procedure, reason: 'Le code de démarche doit être un code de la liste Procedures, ou 00',
      )
    end

    it 'leaves the procedure to the Evidence Broker within the procedure' do
      expect(checked(procedureCode: 'ZZ9').outside_procedure_refusal).to be_nil
    end
  end

  describe 'the answers to the questions of a classification' do
    it 'admits answers named by the UUID of their question' do
      expect(described_class.well_formed_answers?(parameters('1254f10f-406e-4f28-b1ba-d107b93fa264' => 'TC1'))).to be(true)
    end

    it 'refuses a text, an answer named otherwise, an empty answer or a list' do
      [
        'TC1',
        parameters('pas-un-uuid' => 'TC1'),
        parameters('1254f10f-406e-4f28-b1ba-d107b93fa264' => ''),
        parameters('1254f10f-406e-4f28-b1ba-d107b93fa264' => %w[TC1]),
      ].each { |given| expect(described_class.well_formed_answers?(given)).to be(false) }
    end
  end

  def checked(**overrides)
    described_class.new(parameters(**asked, **overrides), texts: %w[procedureCode countryCode requirementId],
      outside_procedure: false)
  end

  def outside(**overrides)
    described_class.new(parameters(**asked, **overrides), texts: [], outside_procedure: true)
  end

  def parameters(**given) = ActionController::Parameters.new(given)
end
