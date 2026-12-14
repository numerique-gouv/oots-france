require 'rails_helper'

RSpec.describe Demo::CardOrigin do
  {
    'http://localhost:3000' => 'http://127.0.0.1:3000',
    'https://oots.example.fr' => 'https://oots.example.fr',
    'https://oots.example.fr/' => 'https://oots.example.fr'
  }.each do |deployment, origin|
    it "loads the card under #{deployment} from #{origin}" do
      allow(Settings).to receive(:oots_france_url).and_return(deployment)

      expect(described_class.url).to eq(origin)
    end
  end
end
