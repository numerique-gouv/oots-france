require 'rails_helper'

# The list the Greek `DSD:ERR:0005` addresses on the acceptance environment,
# captured as it answers: `text/plain`, eight codes, no `name-EN`.
RSpec.describe ClassificationValuesClient do
  subject(:client) { described_class.new }

  let(:address) do
    'https://query.cs.acc.oots.tech.ec.europa.eu/codelists/EL/ProjectathonTestCases/8b3b6a31-9b62-48d7-8926-997df4f91bb5'
  end
  let(:list) { Rails.root.join('spec/fixtures/common_services/classification_list_el_projectathon.gc').read }
  let(:host) { 'query.cs.acc.oots.tech.ec.europa.eu' }
  let(:public_address) { '93.184.216.34' }
  let(:pinned) { [] }

  before do
    allow(PublicHost).to receive(:addresses).with(host).and_return([public_address])
    allow(Net::HTTP).to receive(:new).and_wrap_original { |original, *args| original.call(*args).tap { pinned << it } }
    stub_request(:get, address).to_return(body: list, headers: { 'Content-Type' => 'text/plain;charset=UTF-8' })
  end

  it 'offers each code under its name-Value, the list carrying no name in the language asked' do
    values = client.values(address, language: 'EN')

    expect(values.size).to eq(8)
    expect(values.first).to eq(['TC03 - Evidence request error flow due to Basic Registry error', 'TC03'])
  end

  it 'names each code in the language asked where the list carries it' do
    expect(client.values(address, language: 'EL').first.first).to start_with('TC03 - Ανεπιτυχής')
  end

  # « deprecated: indicates that the value is no longer active ».
  it 'leaves out a deprecated code' do
    stub_request(:get, address).to_return(body: list.sub('<SimpleValue>false</SimpleValue>', '<SimpleValue>true</SimpleValue>'))

    expect(client.values(address, language: 'EN').map(&:last)).not_to include('TC03')
  end

  # « the lifespan of the URI is therefore limited to the DSD request ».
  it 'reads the list again at each call' do
    2.times { client.values(address, language: 'EN') }

    expect(a_request(:get, address)).to have_been_made.twice
  end

  describe 'a list that cannot be read' do
    it 'answers nothing on an error' do
      stub_request(:get, address).to_return(status: 503)

      expect(client.values(address, language: 'EN')).to be_nil
    end

    it 'answers nothing on a body that is no code list' do
      stub_request(:get, address).to_return(body: '<html>maintenance</html>')

      expect(client.values(address, language: 'EN')).to be_nil
    end

    # `R-DSD-ERR-C038` (FATAL).
    it 'follows no address that is not https' do
      expect(client.values(address.sub('https', 'http'), language: 'EN')).to be_nil
      expect(a_request(:get, /codelists/)).not_to have_been_made
    end
  end

  describe 'the host of the address' do
    it 'reads the list at the address verified, the name resolved once' do
      expect(client.values(address, language: 'EN').size).to eq(8)
      expect(PublicHost).to have_received(:addresses).with(host).once
      expect(pinned.map(&:ipaddr)).to eq([public_address])
    end

    it 'tries the next address where the first refuses the connection' do
      allow(PublicHost).to receive(:addresses).with(host).and_return([public_address, '8.8.8.8'])
      stub_request(:get, address).to_raise(Faraday::ConnectionFailed.new('refused')).then
        .to_return(body: list)

      expect(client.values(address, language: 'EN').size).to eq(8)
      expect(pinned.map(&:ipaddr)).to eq([public_address, '8.8.8.8'])
    end

    %w[10.0.0.5 127.0.0.1 169.254.169.254].each do |internal|
      it "reads nothing from a host resolved on #{internal}" do
        allow(PublicHost).to receive(:addresses).with(host).and_return([internal])

        expect(client.values(address, language: 'EN')).to be_nil
        expect(a_request(:get, /codelists/)).not_to have_been_made
      end
    end

    it 'reads nothing from a literal internal address' do
      allow(PublicHost).to receive(:addresses).and_call_original

      expect(client.values('https://[::1]/codelists/EL/list', language: 'EN')).to be_nil
      expect(a_request(:get, /codelists/)).not_to have_been_made
    end

    # One internal address among them is enough: a connection could reach it.
    it 'reads nothing from a host resolved on a public and an internal address' do
      allow(PublicHost).to receive(:addresses).with(host).and_return([public_address, '192.168.1.10'])

      expect(client.values(address, language: 'EN')).to be_nil
      expect(a_request(:get, /codelists/)).not_to have_been_made
    end

    it 'says in the log which address and which host it refused' do
      allow(PublicHost).to receive(:addresses).with(host).and_return(['10.0.0.5'])
      allow(Rails.logger).to receive(:warn)

      client.values(address, language: 'EN')

      expect(Rails.logger).to have_received(:warn).with(a_string_including(address, host, 'interne'))
    end

    it 'gives its reason in the language of the log, whatever language the reader chose' do
      allow(PublicHost).to receive(:addresses).with(host).and_return(['10.0.0.5'])
      allow(Rails.logger).to receive(:warn)

      I18n.with_locale(:en) { client.values(address, language: 'EN') }

      expect(Rails.logger).to have_received(:warn).with(a_string_including("#{host}, est interne"))
    end
  end

  describe 'the size of the list' do
    # A list that would read, but for its size.
    before { stub_request(:get, address).to_return(body: list.ljust(described_class::MAX_LIST_SIZE + 1)) }

    it 'abandons a body above the ceiling' do
      expect(client.values(address, language: 'EN')).to be_nil
    end

    it 'says the ceiling in the log' do
      allow(Rails.logger).to receive(:warn)

      client.values(address, language: 'EN')

      expect(Rails.logger).to have_received(:warn).with(a_string_including(address, '25000000'))
    end
  end

  describe 'the duration of the reading' do
    it 'abandons a reading that lasts more than the timeout' do
      client = described_class.new
      allow(client).to receive(:monotonic).and_return(0.0, 5.0, 11.0)

      expect(client.values(address, language: 'EN')).to be_nil
    end

    it 'reads a list received within the timeout' do
      client = described_class.new
      allow(client).to receive(:monotonic).and_return(0.0, 1.0, 9.0)

      expect(client.values(address, language: 'EN').size).to eq(8)
    end

    it 'tries no further address once the timeout is past' do
      allow(PublicHost).to receive(:addresses).with(host).and_return([public_address, '8.8.8.8'])
      stub_request(:get, address).to_raise(Faraday::ConnectionFailed.new('refused')).then.to_return(body: list)
      client = described_class.new
      allow(client).to receive(:monotonic).and_return(0.0, 1.0, 11.0)

      expect(client.values(address, language: 'EN')).to be_nil
      expect(pinned.map(&:ipaddr)).to eq([public_address])
    end

    it 'says the timeout in the log' do
      client = described_class.new
      allow(client).to receive(:monotonic).and_return(0.0, 5.0, 11.0)
      allow(Rails.logger).to receive(:warn)

      client.values(address, language: 'EN')

      expect(Rails.logger).to have_received(:warn).with(a_string_including(address, 'plus de 10 s'))
    end
  end
end
