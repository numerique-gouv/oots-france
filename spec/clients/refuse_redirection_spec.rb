require 'rails_helper'

RSpec.describe RefuseRedirection do
  let(:url) { 'https://fournisseur.example/reception' }
  let(:connection) do
    Faraday.new do |builder|
      builder.use described_class
      builder.adapter :net_http
    end
  end

  [300, 301, 302, 303, 304, 307, 308, 399].each do |status|
    it "refuses a #{status}, carrying the status alone" do
      stub_request(:get, url).to_return(status:, headers: { 'Location' => 'https://ailleurs.example/' })

      expect { connection.get(url) }.to raise_error(RedirectionError) { |error|
        expect(error.response_status).to eq(status)
        expect(error.message).to include(status.to_s)
        expect(error.message).not_to match(/ailleurs|fournisseur/)
      }
    end
  end

  [200, 204].each do |status|
    it "lets a #{status} through" do
      stub_request(:get, url).to_return(status:)

      expect(connection.get(url).status).to eq(status)
    end
  end
end
