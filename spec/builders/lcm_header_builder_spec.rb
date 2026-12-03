require 'rails_helper'

RSpec.describe LcmHeaderBuilder do
  subject(:header) { Nokogiri::XML(builder.render) }

  let(:builder) do
    described_class.new(payload_id: 'cid:soumission@oots.fr', conversation_id: 'urn:uuid:aaaaaaaa-0000-4000-8000-000000000001',
      recipient: party, original_sender: { id: '13002526500013', type_id: 'urn:cef.eu:names:identifier:EAS:0009' },
      sender: AccessPoint.new(id: 'AP_FR_01', type_id: 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR'))
  end
  let(:party) { 'CS-LCM-AP' }

  def text(path) = header.at_xpath(path, OotsNamespaces::NAMESPACES)&.text

  def property(name) = header.at_xpath("//eb:MessageProperties/eb:Property[@name='#{name}']", OotsNamespaces::NAMESPACES)

  it 'submits under the service LifecycleManager and the action SubmitObjectsRequest' do
    service = header.at_xpath('//eb:Service', OotsNamespaces::NAMESPACES)

    expect([service.text, service['type']]).to eq(['LifecycleManager', 'urn:oasis:names:tc:ebcore:ebrs:ebms:binding:1.0'])
    expect(text('//eb:Action')).to eq('SubmitObjectsRequest')
  end

  it 'goes from France’s access point to the LCM party, for the competent authority' do
    to = header.at_xpath('//eb:To/eb:PartyId', OotsNamespaces::NAMESPACES)

    expect([to.text, to['type']]).to eq(['CS-LCM-AP', 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:oots'])
    expect(text('//eb:From/eb:PartyId')).to eq('AP_FR_01')
    expect([property('finalRecipient').text, property('finalRecipient')['type']])
      .to eq(['CS-LCM-AP', 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:oots'])
    expect([property('originalSender').text, property('originalSender')['type']])
      .to eq(['13002526500013', 'urn:cef.eu:names:identifier:EAS:0009'])
  end

  it 'gives both parties the gateway role of the OOTS PMode' do
    expect(header.xpath('//eb:PartyInfo/*/eb:Role', OotsNamespaces::NAMESPACES).map(&:text))
      .to eq(%w[http://sdg.europa.eu/edelivery/gateway http://sdg.europa.eu/edelivery/gateway])
  end

  it 'names the submission as its conversation, and carries neither ExchangeId nor SpecificationId' do
    expect(text('//eb:ConversationId')).to eq('urn:uuid:aaaaaaaa-0000-4000-8000-000000000001')
    expect([property('ExchangeId'), property('SpecificationId')]).to all(be_nil)
  end

  context 'when the deployment is set on the acceptance party' do
    let(:party) { 'cs-lcm-acceptance' }

    it 'addresses that one instead' do
      expect(text('//eb:To/eb:PartyId')).to eq('cs-lcm-acceptance')
      expect(property('finalRecipient').text).to eq('cs-lcm-acceptance')
    end
  end
end
