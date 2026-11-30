require 'rails_helper'

RSpec.describe Declaration do
  subject(:declaration) { Oots::DeclarationSpecimen.new.declaration }

  def replacing(kind, index = 0, **changes)
    entries = declaration.public_send(kind).dup
    entries[index] = entries[index].with(**changes)
    declaration.with(kind => entries)
  end

  describe '#persist! then .load' do
    it 'gives back the declaration written, its registry identifiers aside' do
      declaration.persist!

      expect(described_class.load.entries.map(&:published)).to eq(declaration.entries.map(&:published))
    end

    it 'keeps every element an entry may carry' do
      full = replacing(:evidence_type_lists, 1, match_type: 'NoMatch', match_descriptions: { 'FR' => 'Aucun' }, evidence_types: [])
        .then { it.with(evidence_types: it.evidence_types.map { |type| type.with(descriptions: { 'FR' => 'Décrit' }) }) }
        .then { it.with(data_services: it.data_services.map { |service| service.with(descriptions: { 'EN' => 'Described' }) }) }
      full.persist!

      expect(described_class.load.entries.map(&:published)).to eq(full.entries.map(&:published))
    end
  end

  # A member without a column would be dropped on writing, and the next
  # submission would remove it from the directories.
  it 'stores every element of every entry, by column or by link' do
    described_class::KINDS.each do |kind|
      model = Declared.model(kind)
      linked = model.reflect_on_all_associations.map(&:name)

      expect(model.entry_class.members - %i[registry_object_id] - model.column_names.map(&:to_sym) - linked).to be_empty, kind.to_s
    end
    expect(Declared::WRITING_ORDER).to match_array(described_class::KINDS)
  end

  describe '#missing' do
    it 'finds nothing missing in a declaration the rules accept' do
      expect(declaration.missing).to be_empty
    end

    it 'names a procedure without its code or its jurisdiction' do
      expect(replacing(:reference_frameworks, procedure_code: nil, country: nil).missing.map(&:rule))
        .to eq(%w[R-LCM-SUB-S069 R-LCM-SUB-S070])
    end

    it 'names a structured distribution of a type without its data model' do
      changed = replacing(:evidence_types, distributions: [{ 'format' => 'application/xml', 'conforms_to' => nil }])

      expect(changed.missing.map(&:rule)).to include('R-EB-SUB-C049')
    end

    it 'names a structured distribution of a data service without its data model' do
      changed = replacing(:data_services, distributions: [{ 'format' => 'application/json', 'languages' => [], 'conforms_to' => nil }])

      expect(changed.missing).to eq([
        described_class::Missing.new(:data_services, '1e4a95b7-87b9-45cb-a6f3-4f4cba63a8fb', 'sdg:ConformsTo (application/json)', 'R-DSD-SUB_RF-C040'),
      ])
    end

    it 'excuses a structured distribution without data model when the service also delivers a PDF' do
      changed = replacing(:data_services, distributions: [
        { 'format' => 'application/json', 'languages' => [], 'conforms_to' => nil },
        { 'format' => 'application/pdf', 'languages' => [], 'conforms_to' => nil },
      ])

      expect(changed.missing).to be_empty
    end

    it 'names, on the type, a data model a data service publishes and the type does not' do
      changed = replacing(:evidence_types, distributions: [])

      expect(changed.missing.map { [it.kind, it.rule] }).to eq([[:evidence_types, 'R-LCM-SUB-S102']])
    end

    it 'names, on the type, a data model it publishes in another format than the data service' do
      changed = replacing(:evidence_types, distributions: [{ 'format' => 'application/xml', 'conforms_to' => Oots::DeclarationSpecimen::DATA_MODEL }])

      expect(changed.missing.map(&:rule)).to eq(['R-LCM-SUB-S103'])
    end

    it 'names a kind of object the declaration holds none of' do
      expect(declaration.with(access_services: []).missing.map(&:rule)).to include('R-LCM-SUB-S062')
    end
  end

  describe '#difference' do
    it 'sees no difference in a registry identifier alone' do
      published = replacing(:evidence_types, registry_object_id: SecureRandom.uuid)

      expect(declaration.difference(published)).to be_none
    end

    it 'compares lists of identifiers whatever order they were read in' do
      published = replacing(:evidence_type_lists, evidence_types: declaration.evidence_type_lists.first.evidence_types.reverse)

      expect(declaration.difference(published)).to be_none
    end

    it 'sorts what a submission would add, modify and remove' do
      published = replacing(:requirements, names: { 'EN' => 'Ancien' }).with(access_services: [])
        .then { it.with(evidence_types: [*it.evidence_types, it.evidence_types.first.with(classification: 'https://autre')]) }

      difference = declaration.difference(published)

      expect(difference.added.map(&:class)).to eq([described_class::AccessService])
      expect(difference.removed.map(&:key)).to eq(['https://autre'])
      expect(difference.changed.sole.elements).to eq(names: [{ 'EN' => 'Ancien' }, declaration.requirements.first.names])
    end
  end
end
