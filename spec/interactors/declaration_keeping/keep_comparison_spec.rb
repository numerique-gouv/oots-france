require 'rails_helper'

RSpec.describe DeclarationKeeping::KeepComparison do
  let(:declaration) { Oots::DeclarationSpecimen.new.declaration }
  let(:clock) { instance_double(Clock, now: Time.zone.local(2026, 12, 2, 14, 2)) }

  before { declaration.persist! }

  it 'keeps the difference with what the directories publish, with its time' do
    reading = instance_double(Directories::FrenchDeclaration, read: declaration.with(reference_frameworks: []))

    described_class.call(reading:, clock:)

    kept = DeclarationComparison.current
    expect(kept.read_at).to eq(clock.now)
    expect(kept.differences.pluck('kind').uniq).to eq(['reference_frameworks'])
  end

  it 'keeps the refusal in its place when a directory does not answer' do
    reading = instance_double(Directories::FrenchDeclaration)
    allow(reading).to receive(:read).and_raise(CommonServicesError.new('Evidence Broker injoignable'))

    described_class.call(reading:, clock:)

    kept = DeclarationComparison.current
    expect(kept).to be_failed
    expect(kept.failure_detail).to eq("L'annuaire a refusé : Evidence Broker injoignable")
  end
end
