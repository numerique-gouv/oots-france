require 'rails_helper'

# The list the Greek `DSD:ERR:0005` addresses on the acceptance environment,
# captured as it answers: `text/plain`, eight codes, no `name-EN`.
RSpec.describe ClassificationValuesClient do
  subject(:client) { described_class.new }

  let(:address) do
    'https://query.cs.acc.oots.tech.ec.europa.eu/codelists/EL/ProjectathonTestCases/8b3b6a31-9b62-48d7-8926-997df4f91bb5'
  end
  let(:list) { Rails.root.join('spec/fixtures/common_services/classification_list_el_projectathon.gc').read }
  # Not of the Semantic Repository: where the first list fails, no other is read.
  let(:scheme) { 'https://exemple.test/codelists/EL/Liste' }
  let(:host) { 'query.cs.acc.oots.tech.ec.europa.eu' }
  let(:public_address) { '93.184.216.34' }
  let(:pinned) { [] }

  before do
    allow(PublicHost).to receive(:addresses).with(host).and_return([public_address])
    allow(Net::HTTP).to receive(:new).and_wrap_original { |original, *args| original.call(*args).tap { pinned << it } }
    stub_request(:get, address).to_return(body: list, headers: { 'Content-Type' => 'text/plain;charset=UTF-8' })
  end

  it 'offers each code under its name-Value, the list carrying no name in the language asked' do
    values = client.values(address, scheme:, language: 'EN')

    expect(values.size).to eq(8)
    expect(values.first).to eq(['TC03 - Evidence request error flow due to Basic Registry error', 'TC03'])
  end

  it 'names each code in the language asked where the list carries it' do
    expect(client.values(address, scheme:, language: 'EL').first.first).to start_with('TC03 - Ανεπιτυχής')
  end

  # « deprecated: indicates that the value is no longer active ».
  it 'leaves out a deprecated code' do
    stub_request(:get, address).to_return(body: list.sub('<SimpleValue>false</SimpleValue>', '<SimpleValue>true</SimpleValue>'))

    expect(client.values(address, scheme:, language: 'EN').map(&:last)).not_to include('TC03')
  end

  # « the lifespan of the URI is therefore limited to the DSD request ».
  it 'reads the list again at each call' do
    2.times { client.values(address, scheme:, language: 'EN') }

    expect(a_request(:get, address)).to have_been_made.twice
  end

  describe 'a list that cannot be read' do
    it 'answers nothing on an error' do
      stub_request(:get, address).to_return(status: 503)

      expect(client.values(address, scheme:, language: 'EN')).to be_nil
    end

    it 'answers nothing on a body that is no code list' do
      stub_request(:get, address).to_return(body: '<html>maintenance</html>')

      expect(client.values(address, scheme:, language: 'EN')).to be_nil
    end

    # `R-DSD-ERR-C038` (FATAL).
    it 'follows no address that is not https' do
      expect(client.values(address.sub('https', 'http'), scheme:, language: 'EN')).to be_nil
      expect(a_request(:get, /codelists/)).not_to have_been_made
    end
  end

  describe 'the host of the address' do
    it 'reads the list at the address verified, the name resolved once' do
      expect(client.values(address, scheme:, language: 'EN').size).to eq(8)
      expect(PublicHost).to have_received(:addresses).with(host).once
      expect(pinned.map(&:ipaddr)).to eq([public_address])
    end

    it 'tries the next address where the first refuses the connection' do
      allow(PublicHost).to receive(:addresses).with(host).and_return([public_address, '8.8.8.8'])
      stub_request(:get, address).to_raise(Faraday::ConnectionFailed.new('refused')).then
        .to_return(body: list)

      expect(client.values(address, scheme:, language: 'EN').size).to eq(8)
      expect(pinned.map(&:ipaddr)).to eq([public_address, '8.8.8.8'])
    end

    %w[10.0.0.5 127.0.0.1 169.254.169.254].each do |internal|
      it "reads nothing from a host resolved on #{internal}" do
        allow(PublicHost).to receive(:addresses).with(host).and_return([internal])

        expect(client.values(address, scheme:, language: 'EN')).to be_nil
        expect(a_request(:get, /codelists/)).not_to have_been_made
      end
    end

    it 'reads nothing from a literal internal address' do
      allow(PublicHost).to receive(:addresses).and_call_original

      expect(client.values('https://[::1]/codelists/EL/list', scheme:, language: 'EN')).to be_nil
      expect(a_request(:get, /codelists/)).not_to have_been_made
    end

    # One internal address among them is enough: a connection could reach it.
    it 'reads nothing from a host resolved on a public and an internal address' do
      allow(PublicHost).to receive(:addresses).with(host).and_return([public_address, '192.168.1.10'])

      expect(client.values(address, scheme:, language: 'EN')).to be_nil
      expect(a_request(:get, /codelists/)).not_to have_been_made
    end

    it 'says in the log which address and which host it refused' do
      allow(PublicHost).to receive(:addresses).with(host).and_return(['10.0.0.5'])
      allow(Rails.logger).to receive(:warn)

      client.values(address, scheme:, language: 'EN')

      expect(Rails.logger).to have_received(:warn).with(a_string_including(address, host, 'interne'))
    end

    it 'gives its reason in the language of the log, whatever language the reader chose' do
      allow(PublicHost).to receive(:addresses).with(host).and_return(['10.0.0.5'])
      allow(Rails.logger).to receive(:warn)

      I18n.with_locale(:en) { client.values(address, scheme:, language: 'EN') }

      expect(Rails.logger).to have_received(:warn).with(a_string_including("#{host}, est interne"))
    end
  end

  describe 'the size of the list' do
    # A list that would read, but for its size.
    before { stub_request(:get, address).to_return(body: list.ljust(described_class::MAX_LIST_SIZE + 1)) }

    it 'abandons a body above the ceiling' do
      expect(client.values(address, scheme:, language: 'EN')).to be_nil
    end

    it 'says the ceiling in the log' do
      allow(Rails.logger).to receive(:warn)

      client.values(address, scheme:, language: 'EN')

      expect(Rails.logger).to have_received(:warn).with(a_string_including(address, '25000000'))
    end
  end

  describe 'the duration of the reading' do
    it 'abandons a reading that lasts more than the timeout' do
      client = described_class.new
      allow(client).to receive(:monotonic).and_return(0.0, 5.0, 11.0)

      expect(client.values(address, scheme:, language: 'EN')).to be_nil
    end

    it 'reads a list received within the timeout' do
      client = described_class.new
      allow(client).to receive(:monotonic).and_return(0.0, 1.0, 9.0)

      expect(client.values(address, scheme:, language: 'EN').size).to eq(8)
    end

    it 'tries no further address once the timeout is past' do
      allow(PublicHost).to receive(:addresses).with(host).and_return([public_address, '8.8.8.8'])
      stub_request(:get, address).to_raise(Faraday::ConnectionFailed.new('refused')).then.to_return(body: list)
      client = described_class.new
      allow(client).to receive(:monotonic).and_return(0.0, 1.0, 11.0)

      expect(client.values(address, scheme:, language: 'EN')).to be_nil
      expect(pinned.map(&:ipaddr)).to eq([public_address])
    end

    it 'says the timeout in the log' do
      client = described_class.new
      allow(client).to receive(:monotonic).and_return(0.0, 5.0, 11.0)
      allow(Rails.logger).to receive(:warn)

      client.values(address, scheme:, language: 'EN')

      expect(Rails.logger).to have_received(:warn).with(a_string_including(address, 'plus de 10 s'))
    end
  end

  # Chapter 3.1.4 §4.4.3.3: « via the SR with all values included using the
  # schemeID […] and adding "?redirect=yes" as postfix ».
  describe 'the list of the Semantic Repository, where the first cannot be read' do
    let(:scheme) { 'https://sr.acc.oots.tech.ec.europa.eu/codelists/EL/ProjectathonTestCases' }
    let(:repository) { "#{scheme}?redirect=yes" }
    let(:page) { 'https://code.europa.eu/oots/tdd/ms_assets/blob/acceptance_sr/ms_classifications/EL/ProjectathonTestCases/1.0.gc' }
    let(:file) { 'https://code.europa.eu/oots/tdd/ms_assets/-/raw/acceptance_sr/ms_classifications/EL/ProjectathonTestCases/1.0.gc' }

    before do
      allow(PublicHost).to receive(:addresses).with('sr.acc.oots.tech.ec.europa.eu').and_return([public_address])
      allow(PublicHost).to receive(:addresses).with('code.europa.eu').and_return(['93.184.216.35'])
      stub_request(:get, address).to_return(status: 404)
      stub_request(:get, repository).to_return(status: 302, headers: { 'Location' => page })
      stub_request(:get, file).to_return(body: list, headers: { 'Content-Type' => 'text/plain; charset=utf-8' })
    end

    it 'reads nothing there when the first list reads' do
      stub_request(:get, address).to_return(body: list)

      expect(client.values(address, scheme:, language: 'EN').size).to eq(8)
      expect(a_request(:get, repository)).not_to have_been_made
    end

    it 'offers the active codes of the file its redirection leads to' do
      expect(client.values(address, scheme:, language: 'EN').map(&:last)).to eq(%w[TC03 TC06 TC09 TC01 TC10 TC02 TC04 TC08])
    end

    it 'reads the file itself where the redirection leads to its page on code.europa.eu' do
      client.values(address, scheme:, language: 'EN')

      expect(a_request(:get, file)).to have_been_made.once
      expect(a_request(:get, page)).not_to have_been_made
    end

    it 'reads it whatever stopped the first, a list with no active code included' do
      stub_request(:get, address).to_return(body: list.gsub('<SimpleValue>false</SimpleValue>', '<SimpleValue>true</SimpleValue>'))

      expect(client.values(address, scheme:, language: 'EN').size).to eq(8)
    end

    it 'leaves out a deprecated code, and names each other in the language of the question' do
      stub_request(:get, file).to_return(body: list.sub('<SimpleValue>false</SimpleValue>', '<SimpleValue>true</SimpleValue>'))

      values = client.values(address, scheme:, language: 'EL')

      expect(values.map(&:last)).not_to include('TC03')
      expect(values.first.first).to start_with('TC06 - ')
      expect(values.first.first).to match(/\p{Greek}/)
    end

    # `R-DSD-ERR-C033` (FATAL).
    [
      'https://exemple.test/codelists/EL/Liste',
      'https://sr.acc.oots.tech.ec.europa.eu.exemple.test/codelists/EL/Liste',
      'https://sr.acc.oots.tech.ec.europa.eu/codelists/EL/Liste/autre',
      'https://sr.acc.oots.tech.ec.europa.eu/codelists/EL/Liste?format=gc',
      'https://sr.acc.oots.tech.ec.europa.eu/codelists/ELL/Liste',
      'https://sr.acc.oots.tech.ec.europa.eu/codelists/EL/Liste-1',
      'https://sr.oots.tech.ec.europa.eu/codelists/EL/Liste',
    ].each do |other|
      it "reads nothing for #{other}, not a list of the Semantic Repository of the directories read" do
        expect(client.values(address, scheme: other, language: 'EN')).to be_nil
        expect(a_request(:get, /redirect=yes/)).not_to have_been_made
      end
    end

    it 'reads the file at its own address where the page is not on code.europa.eu' do
      elsewhere = 'https://exemple.test/oots/blob/1.0.gc'
      allow(PublicHost).to receive(:addresses).with('exemple.test').and_return(['93.184.216.36'])
      stub_request(:get, repository).to_return(status: 302, headers: { 'Location' => elsewhere })
      stub_request(:get, elsewhere).to_return(body: list)

      expect(client.values(address, scheme:, language: 'EN').size).to eq(8)
    end

    it 'reads the file where the redirection leads to a page under /-/blob/' do
      stub_request(:get, repository).to_return(status: 302, headers: { 'Location' => file.sub('/-/raw/', '/-/blob/') })

      expect(client.values(address, scheme:, language: 'EN').size).to eq(8)
    end

    it 'follows three redirections, and abandons the fourth' do
      hops = (1..4).map { "https://sr.acc.oots.tech.ec.europa.eu/hop/#{it}" }
      stub_request(:get, repository).to_return(status: 302, headers: { 'Location' => hops.first })
      hops.each_cons(2) { |from, to| stub_request(:get, from).to_return(status: 302, headers: { 'Location' => to }) }
      stub_request(:get, hops.last).to_return(status: 302, headers: { 'Location' => page })

      expect(client.values(address, scheme:, language: 'EN')).to be_nil
      expect(a_request(:get, hops[2])).to have_been_made
      expect(a_request(:get, hops.last)).not_to have_been_made
    end

    it 'reads a file three redirections away' do
      hops = (1..2).map { "https://sr.acc.oots.tech.ec.europa.eu/hop/#{it}" }
      stub_request(:get, repository).to_return(status: 301, headers: { 'Location' => hops.first })
      stub_request(:get, hops.first).to_return(status: 307, headers: { 'Location' => '/hop/2' })
      stub_request(:get, hops.last).to_return(status: 302, headers: { 'Location' => page })

      expect(client.values(address, scheme:, language: 'EN').size).to eq(8)
    end

    it 'follows no redirection to an address that is not https' do
      stub_request(:get, repository).to_return(status: 302, headers: { 'Location' => file.sub('https', 'http') })

      expect(client.values(address, scheme:, language: 'EN')).to be_nil
      expect(a_request(:get, /code\.europa\.eu/)).not_to have_been_made
    end

    it 'reads nothing from a host it is redirected to whose address is internal' do
      allow(PublicHost).to receive(:addresses).with('code.europa.eu').and_return(['10.0.0.5'])

      expect(client.values(address, scheme:, language: 'EN')).to be_nil
      expect(a_request(:get, file)).not_to have_been_made
    end

    it 'abandons a file above the ceiling' do
      stub_request(:get, file).to_return(body: list.ljust(described_class::MAX_LIST_SIZE + 1))

      expect(client.values(address, scheme:, language: 'EN')).to be_nil
    end

    describe 'the duration of the reading' do
      let(:client) { described_class.new.tap { |client| allow(client).to receive(:monotonic) { clock.first } } }
      let(:clock) { [0.0] }

      it 'abandons a file not received 10 seconds after the request to the Semantic Repository' do
        stub_request(:get, file).to_return do
          clock[0] = 10.5
          { body: list }
        end

        expect(client.values(address, scheme:, language: 'EN')).to be_nil
      end

      it 'counts the redirections within the same 10 seconds' do
        stub_request(:get, repository).to_return do
          clock[0] = 6.0
          { status: 302, headers: { 'Location' => page } }
        end
        stub_request(:get, file).to_return do
          clock[0] = 10.5
          { body: list }
        end

        expect(client.values(address, scheme:, language: 'EN')).to be_nil
      end

      it 'reads it all the same where the first reading was abandoned on its own duration' do
        stub_request(:get, address).to_return do
          clock[0] = 10.5
          { body: list }
        end

        expect(client.values(address, scheme:, language: 'EN').size).to eq(8)
      end
    end

    describe 'the log' do
      before { allow(Rails.logger).to receive(:warn) }

      it 'says nothing when the first list reads' do
        stub_request(:get, address).to_return(body: list)

        client.values(address, scheme:, language: 'EN')

        expect(Rails.logger).not_to have_received(:warn)
      end

      it 'says the first list was read instead at the Semantic Repository' do
        client.values(address, scheme:, language: 'EN')

        expect(Rails.logger).to have_received(:warn).once
          .with(a_string_including(address, '404', "lue à la place dans le Semantic Repository (#{repository})"))
      end

      it 'names the address of the Semantic Repository that failed' do
        stub_request(:get, file).to_return(status: 404)

        client.values(address, scheme:, language: 'EN')

        expect(Rails.logger).to have_received(:warn).once.with(a_string_including("(#{repository}) : #{file} : "))
      end

      it 'says why neither list could be read' do
        client.values(address, scheme: 'https://exemple.test/codelists/EL/Liste', language: 'EN')

        expect(Rails.logger).to have_received(:warn).once
          .with(a_string_including(address, '404', 'illisible aussi dans le Semantic Repository', "n'est pas une liste du Semantic Repository"))
      end
    end
  end
end
