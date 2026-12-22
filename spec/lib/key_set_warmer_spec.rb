require 'rails_helper'

# OOTS-426 RG24, RG25, CA22: the key sets the deployment reads on itself, read
# at startup and again before they expire, into the cache the requests read.
RSpec.describe KeySetWarmer do
  let(:key) { JWT::JWK.new(OpenSSL::PKey::EC.generate('prime256v1')) }
  let(:demo_keys) { PublicAddress.demo_key_set(Demo::Registrations.address) }

  before do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    Demo::Registrations.register!(**PublicAddress.demo_registration(Demo::Registrations.address))
    [demo_keys, PublicAddress.key_set].each do |url|
      stub_request(:get, url).to_return(body: { keys: [key.export] }.to_json)
    end
  end

  it 'leaves both sets in the cache, which five openings then read without asking again' do
    described_class.call

    5.times { [demo_keys, PublicAddress.key_set].each { |url| JwksFetcher.new.call(url) } }

    expect(a_request(:get, demo_keys)).to have_been_made.once
    expect(a_request(:get, PublicAddress.key_set)).to have_been_made.once
  end

  # OOTS-408 RG35, CA27, OOTS-409 RG22: the registrations of the example
  # procedures among those read.
  it 'reads the registration of every entrance, the example procedures among them' do
    requesters = Directories::EvidenceRequesters.new
    allow(requesters).to receive(:find).and_call_original

    described_class.call(requesters:)

    expect(requesters).to have_received(:find).with(Demo::Entrance::EXAMPLE.requester_id)
    expect(requesters).to have_received(:find).with(Demo::Entrance::BELGIAN_EXAMPLE.requester_id)
  end

  # Held anew before they expire, so that an idle spell leaves no request to read them.
  it 'reads again a set the cache still holds' do
    2.times { described_class.call }

    expect(a_request(:get, demo_keys)).to have_been_made.twice
  end

  it 'logs a reading that failed, naming the set, and goes on with the others' do
    stub_request(:get, demo_keys).to_timeout
    allow(Rails.logger).to receive(:error)

    expect { described_class.call }.not_to raise_error

    expect(Rails.logger).to have_received(:error).with(/#{Regexp.escape(demo_keys)}/)
    expect(a_request(:get, PublicAddress.key_set)).to have_been_made.once
  end

  it 'reads the set of the deployment when the demonstration is not registered' do
    RequesterRegistration.destroy_all
    allow(Rails.logger).to receive(:error).and_return(true)

    described_class.call

    expect(a_request(:get, PublicAddress.key_set)).to have_been_made.once
  end

  it 'reads again every `INTERVAL`, whatever a round raised' do
    allow(described_class).to receive(:call).and_raise(RuntimeError, 'panne')
    rounds = 0
    allow(described_class).to receive(:sleep) { raise StopIteration if (rounds += 1) == 2 }
    allow(Rails.logger).to receive(:error)

    described_class.keep_warm

    expect(described_class).to have_received(:call).twice
    expect(described_class).to have_received(:sleep).with(described_class::INTERVAL).twice
  end

  it 'reads again what failed at the first request that needs it' do
    stub_request(:get, demo_keys).to_timeout.then.to_return(body: { keys: [key.export] }.to_json)
    allow(Rails.logger).to receive(:error)
    described_class.call

    expect(JwksFetcher.new.call(demo_keys).pluck(:kid)).to eq([key.kid])
  end
end
