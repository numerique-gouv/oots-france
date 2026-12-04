require 'rails_helper'

RSpec.describe FieldErrorsHelper do
  let(:errors) do
    ActiveModel::Errors.new(AuditEventFilter.new).tap { |each| each.add(:country_code, :format) }
  end

  it 'marks the group of a field in error, and only that one' do
    expect(helper.field_group_class('fr-input-group', errors, :country_code)).to eq('fr-input-group fr-input-group--error')
    expect(helper.field_group_class('fr-select-group', errors, :event_type)).to eq('fr-select-group')
  end

  it 'marks the field invalid and points it at its messages' do
    expect(helper.field_error_attributes(errors, :country_code))
      .to eq(aria: { invalid: true, describedby: 'country_code-messages' })
    expect(helper.field_error_attributes(errors, :event_type)).to eq({})
  end

  it 'writes the sentence of the alert under the field' do
    block = Nokogiri::HTML.fragment(helper.field_error_messages(errors, :country_code)).at('.fr-messages-group')

    expect(block['id']).to eq('country_code-messages')
    expect(block.css('.fr-message.fr-message--error').map(&:text)).to eq(["#{errors.full_messages_for(:country_code).first}."])
    expect(helper.field_error_messages(errors, :event_type)).to be_nil
  end

  it 'writes a hint in the same group, ahead of the errors, the field pointing at it' do
    block = Nokogiri::HTML.fragment(helper.field_error_messages(errors, :country_code, hint: 'Deux lettres')).at('.fr-messages-group')

    expect(block.css('.fr-message').map(&:text).first).to eq('Deux lettres')
    expect(helper.field_error_attributes(errors, :event_type, hint: 'Un type'))
      .to eq(aria: { describedby: 'event_type-messages' })
  end
end
