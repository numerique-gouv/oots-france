# The error state of a console field, as the DSFR's input component writes it:
# the field `aria-invalid`, its group marked, and the message under it named
# by its `aria-describedby`.
module FieldErrorExpectations
  def expect_field_in_error(body, name)
    field = body.at_css("[name='#{name}']")
    expect(field['aria-invalid']).to eq('true')

    messages = body.at_css("##{field['aria-describedby']}")
    expect(field.ancestors('.fr-input-group--error, .fr-select-group--error')).to be_present
    expect(messages.css('.fr-message--error')).to be_present
    messages
  end

  # The DSFR's forms pattern puts the alert that sums up the errors above the
  # form: the first form after it is the one it speaks of.
  def expect_alert_above_form(body, action)
    expect(body.at_css('.fr-alert--error').at_xpath('following::form[1]')['action']).to eq(action)
  end
end

RSpec.configure { |config| config.include FieldErrorExpectations, type: :request }
