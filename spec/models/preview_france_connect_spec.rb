require 'rails_helper'

# RG4 and RG5 of OOTS-438.
RSpec.describe PreviewFranceConnect do
  subject(:chosen) { described_class.for(preview_session).name }

  let(:preview_session) { create(:preview_session) }

  def requested(location: preview_session.location, incoming: false, fake_france_connect: true)
    create(:exchange, :preview_required, preview_location: location, incoming:, fake_france_connect:)
  end

  describe 'on a deployment that declares both FranceConnect+' do
    before { declare_france_connect(fake_france_connect, real_france_connect) }

    it 'chooses the fake for a request France sent for a user the fake identified' do
      requested

      expect(chosen).to eq(FranceConnectInstance::FAKE)
    end

    it 'chooses the real one where nothing marks the request' do
      requested(fake_france_connect: false)

      expect(chosen).to eq('real')
    end

    # CA6: what a correspondent sends is never read.
    it 'chooses the real one for a request France received' do
      requested(incoming: true)

      expect(chosen).to eq('real')
    end

    it 'chooses the real one for a request whose preview is at another address' do
      requested(location: create(:preview_session).location)

      expect(chosen).to eq('real')
    end
  end

  it 'chooses the real one on a deployment that does not declare the fake' do
    declare_france_connect(real_france_connect)
    requested

    expect(chosen).to eq('real')
  end

  it 'chooses the fake on a deployment that declares only it' do
    declare_france_connect(fake_france_connect)

    expect(chosen).to eq(FranceConnectInstance::FAKE)
  end
end
