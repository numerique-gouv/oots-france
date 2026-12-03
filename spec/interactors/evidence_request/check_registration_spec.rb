require 'rails_helper'

RSpec.describe EvidenceRequest::CheckRegistration do
  let(:requester) { build(:evidence_requester, procedure_codes: %w[T1 00], preview_exemptions: %w[00]) }

  def check(procedure_code, preview_possible: true)
    described_class.call(requester:, procedure_code:, preview_possible:)
  end

  it 'lets through a procedure the registration carries' do
    expect(check('T1')).to be_success
  end

  # Chapter 1 §7.9: only what is lawful in the procedure the user executes.
  it 'refuses a procedure the registration does not carry' do
    expect(check('R1').error).to include(key: :procedure_not_registered, errors: [/R1/])
  end

  # Chapter 4.5.1 §2.6: the exemption is the procedure's.
  it 'refuses to waive the preview under a procedure that declares no exemption' do
    expect(check('T1', preview_possible: false).error).to include(key: :exemption_not_declared)
  end

  it 'waives it under a procedure that declares one' do
    expect(check('00', preview_possible: false)).to be_success
  end
end
