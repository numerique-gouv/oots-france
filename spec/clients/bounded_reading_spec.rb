require 'rails_helper'
require 'webrick'

RSpec.describe BoundedReading do
  let(:chunks) { %w[aaaa bbbb cccc] }
  let(:status) { 200 }
  let(:abandons) { [] }

  before { WebMock.allow_net_connect! }

  after { WebMock.disable_net_connect! }

  def reading(limit: 100, timeout: 10, instants: [0.0], successes_only: false)
    clock = -> { instants.size > 1 ? instants.shift : instants.first }
    described_class.new(limit:, timeout:, clock:, successes_only:) do |reason, bound|
      abandons << [reason, bound]
      raise StandardError, reason.to_s
    end
  end

  def chunked_server
    WEBrick::HTTPServer.new(BindAddress: '127.0.0.1', Port: 0, Logger: WEBrick::Log.new(File::NULL), AccessLog: [])
      .tap do |server|
        server.mount_proc('/body') do |_, response|
          response.status = status
          response.chunked = true
          response.body = proc { |out| chunks.each { out.write(it) } }
        end
      end
  end

  def serving
    server = chunked_server
    thread = Thread.new { server.start }
    yield Faraday.new(url: "http://127.0.0.1:#{server.config[:Port]}") { it.adapter :net_http }
  ensure
    server.shutdown
    thread.join
  end

  it 'returns the answer and its whole body' do
    serving do |connection|
      response, body = reading.read(connection, '/body')

      expect([response.status, body]).to eq([200, 'aaaabbbbcccc'])
    end
  end

  it 'abandons a body whose chunks together exceed the limit' do
    serving { |connection| expect { reading(limit: 10).read(connection, '/body') }.to raise_error(StandardError, 'too_large') }

    expect(abandons).to eq([[:too_large, 10]])
  end

  it 'abandons before calling once the deadline has passed' do
    late = reading(instants: [0.0, 11.0])

    expect { late.read(instance_double(Faraday::Connection), '/body') }.to raise_error(StandardError, 'too_long')
    expect(abandons).to eq([[:too_long, 10]])
  end

  it 'abandons a body whose chunks each come in time but together too late' do
    slow = reading(instants: [0.0, 0.0, 4.0, 8.0, 12.0])

    serving { |connection| expect { slow.read(connection, '/body') }.to raise_error(StandardError, 'too_long') }
  end

  it 'checks the deadline before the size' do
    late_and_large = reading(limit: 2, instants: [0.0, 0.0, 11.0])

    serving { |connection| expect { late_and_large.read(connection, '/body') }.to raise_error(StandardError, 'too_long') }
  end

  context 'with an answer that is not a success' do
    let(:status) { 500 }

    it 'counts its body by default' do
      serving { |connection| expect { reading(limit: 10).read(connection, '/body') }.to raise_error(StandardError, 'too_large') }
    end

    it 'neither keeps nor counts its body when only successes are read' do
      serving do |connection|
        response, body = reading(limit: 10, successes_only: true).read(connection, '/body')

        expect([response.status, body]).to eq([500, ''])
      end
    end

    it 'still checks the deadline on its body when only successes are read' do
      slow = reading(instants: [0.0, 0.0, 11.0], successes_only: true)

      serving { |connection| expect { slow.read(connection, '/body') }.to raise_error(StandardError, 'too_long') }
    end
  end
end
