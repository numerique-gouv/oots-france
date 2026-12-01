require 'rails_helper'

RSpec.describe Directories::RecordedQuery do
  let(:snapshot) { take_snapshot }

  it 'answers the Evidence Broker from the copy, through its parser' do
    client = EvidenceBrokerClient.new(query: described_class.new(snapshot))

    expect(client.requirements.map(&:label)).to contain_exactly('(TEST) Test Requirement', '(TEST) Test Requirement 2')
  end

  it 'replays a refusal it kept, with its code' do
    client = EvidenceBrokerClient.new(query: described_class.new(snapshot))

    expect { client.evidence_type_lists(requirement_id: DirectorySnapshots::EMPTY_REQUIREMENT) }
      .to raise_error(CommonServicesError) { |error| expect(error.code).to eq('EB:ERR:0001') }
  end

  # CA5: Italy answered under `oots-cs:v1.2`, whose lists name no jurisdiction.
  it 'reads each answer under the version it was answered under' do
    client = EvidenceBrokerClient.new(query: described_class.new(take_snapshot(italy: true)))

    lists = client.evidence_type_lists(requirement_id: DirectorySnapshots::ITALIAN_REQUIREMENT, country_code: 'IT')

    expect(lists.map(&:country)).to eq(['IT'])
  end

  it "raises what made a country's instance unreadable, for a question naming it" do
    snapshot = take_snapshot(italy: true, italian: {},
      absences: { 'IT' => CommonServicesError.new('Service injoignable', code: 'EB:ERR:0004') })
    client = EvidenceBrokerClient.new(query: described_class.new(snapshot))

    expect { client.requirements(country_code: 'IT') }
      .to raise_error(CommonServicesError, 'Service injoignable') { |error| expect(error.code).to eq('EB:ERR:0004') }
  end

  it 'raises RecordNotFound for any other question it holds no answer to' do
    client = EvidenceBrokerClient.new(query: described_class.new(snapshot))

    expect { client.requirements(country_code: 'IT') }.to raise_error(ActiveRecord::RecordNotFound)
  end
end
