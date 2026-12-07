require 'rails_helper'

RSpec.describe ExchangeState do
  include ActiveSupport::Testing::TimeHelpers

  it 'hands back the reference the service provider gave' do
    exchange = build(:exchange, reference: 'dossier-42')

    expect(described_class.new(exchange).to_h).to include(reference: 'dossier-42')
  end

  it 'says nothing of a reference the service provider never gave' do
    expect(described_class.new(build(:exchange)).to_h).not_to have_key(:reference)
  end

  # CA7 of OOTS-357.
  describe 'the evidence awaiting withdrawal' do
    let(:exchange) { create(:exchange, :sent) }
    let(:part) { MimePart.new(mime_type: 'application/pdf', content_id: 'cid:piece@oots', content: '%PDF') }

    it 'says before when to withdraw it, while it waits' do
      freeze_time do
        exchange.hold_evidence!(part)

        expect(described_class.new(exchange).to_h).to include(documentARetirerAvant: 24.hours.from_now.iso8601)
      end
    end

    it 'says nothing once it is withdrawn or erased' do
      exchange.hold_evidence!(part)
      exchange.held_evidence.destroy!

      expect(described_class.new(exchange.reload).to_h).not_to have_key(:documentARetirerAvant)
    end

    it 'says nothing past the term, though the sweep has not run' do
      exchange.hold_evidence!(part)

      travel_to(25.hours.from_now) do
        expect(described_class.new(exchange).to_h).not_to have_key(:documentARetirerAvant)
      end
    end

    it 'says nothing of evidence pushed' do
      exchange.delivered!

      expect(described_class.new(exchange).to_h).not_to have_key(:documentARetirerAvant)
    end
  end
end
