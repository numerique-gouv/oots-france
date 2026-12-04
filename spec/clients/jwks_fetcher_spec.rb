require 'rails_helper'

RSpec.describe JwksFetcher do
  include ActiveSupport::Testing::TimeHelpers

  subject(:fetcher) { described_class.new }

  let(:url) { 'https://fournisseur.example/jwks' }
  let(:old_key) { JWT::JWK.new(OpenSSL::PKey::EC.generate('prime256v1')) }
  let(:new_key) { JWT::JWK.new(OpenSSL::PKey::EC.generate('prime256v1')) }

  # Production's store: its `unless_exist` ignores expiry, which the MemoryStore's
  # does not, so only this one shows a marker that would never lapse.
  before { allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::FileStore.new(Dir.mktmpdir)) }

  def publish(url, *keys, status: 200)
    stub_request(:get, url).to_return(status:, body: { keys: keys.map(&:export) }.to_json)
  end

  def kids(set) = set.map { |key| key[:kid] }

  it 'reads the address when nothing is held' do
    publish(url, old_key)

    expect(kids(fetcher.call(url))).to eq([old_key.kid])
    expect(a_request(:get, url)).to have_been_made.once
  end

  it 'gives up on an address after ten seconds, opening as answering' do
    expect(fetcher.send(:connection).options.to_h).to include(open_timeout: 10, timeout: 10)
  end

  it 'raises on an address that does not answer, and holds nothing' do
    stub_request(:get, url).to_timeout

    expect { fetcher.call(url) }.to raise_error(Faraday::Error)
    expect(Rails.cache.exist?("jwks/#{url}")).to be(false)
  end

  describe 'a forced reading' do
    before do
      publish(url, old_key)
      fetcher.call(url)
      publish(url, new_key)
    end

    it 'reads the address again and returns the key just published' do
      expect(kids(fetcher.call(url, force: true))).to eq([new_key.kid])
      expect(a_request(:get, url)).to have_been_made.twice
    end

    it 'happens once a minute at most, the set held being returned meanwhile' do
      fetcher.call(url, force: true)

      sets = Array.new(10) { fetcher.call(url, force: true) }

      expect(sets.map { |set| kids(set) }.uniq).to eq([[new_key.kid]])
      expect(a_request(:get, url)).to have_been_made.twice

      travel(61.seconds) { fetcher.call(url, force: true) }

      expect(a_request(:get, url)).to have_been_made.times(3)
    end

    it 'counts a reading that failed' do
      publish(url, status: 500)

      expect { fetcher.call(url, force: true) }.to raise_error(Faraday::ServerError)
      expect(kids(fetcher.call(url, force: true))).to eq([old_key.kid])
      expect(a_request(:get, url)).to have_been_made.twice
    end

    it 'is not spent by an ordinary reading' do
      travel(described_class::CACHE_DURATION + 1.second) do
        fetcher.call(url)
        publish(url, old_key)

        expect(kids(fetcher.call(url, force: true))).to eq([old_key.kid])
      end
      expect(a_request(:get, url)).to have_been_made.times(3)
    end

    it 'is limited per address' do
      other = 'https://autre.example/jwks'
      publish(other, old_key)
      fetcher.call(other)
      fetcher.call(url, force: true)

      fetcher.call(other, force: true)

      expect(a_request(:get, other)).to have_been_made.twice
    end
  end
end
