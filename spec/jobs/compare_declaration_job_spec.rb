require 'rails_helper'

RSpec.describe CompareDeclarationJob do
  it 'keeps a comparison' do
    allow(DeclarationKeeping::KeepComparison).to receive(:call)

    described_class.perform_now

    expect(DeclarationKeeping::KeepComparison).to have_received(:call)
  end
end
