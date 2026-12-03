require 'rails_helper'

RSpec.describe LcmResponseParser do
  def parsed(xml) = described_class.new(Nokogiri::XML(xml))

  it 'reads a success and the request it answers' do
    response = parsed(lcm_success('urn:uuid:aaaaaaaa-0000-4000-8000-000000000001'))

    expect(response).to be_success
    expect(response.request_id).to eq('urn:uuid:aaaaaaaa-0000-4000-8000-000000000001')
  end

  it 'reads each exception of a failure, its type reduced to its local name' do
    response = parsed(lcm_failure(nil, type: 'rs:AuthorizationExceptionType', code: 'LCM:ERR:0003', detail: 'Détail'))

    expect(response).to be_failure
    expect(response.request_id).to be_nil
    expect(response.exceptions).to eq([{ 'type' => 'AuthorizationExceptionType', 'code' => 'LCM:ERR:0003',
                                         'message' => 'Soumission refusée', 'severity' => 'urn:oasis:names:tc:ebxml-regrep:ErrorSeverityType:Error',
                                         'detail' => 'Détail' }])
  end

  it 'refuses what is not a registry response' do
    expect { parsed('<autre/>') }.to raise_error(UnreadableMessageError, /rs:RegistryResponse/)
  end
end
