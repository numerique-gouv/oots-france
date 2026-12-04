require 'rails_helper'

RSpec.describe Directories::ProductionSweep do
  subject(:sweep) { described_class.new }

  let!(:resolver) { serve_production_directories }

  # The deployment exchanges in acceptance, through a proxy; the copy is read
  # from production all the same.
  before do
    allow(Settings).to receive_messages(common_services_environment: 'acc')
    allow(Settings).to receive(:common_services_base_url).and_return('https://mandataire.example')
  end

  def bodies(result) = result.answers.transform_values(&:body)

  it 'records every answer the public page reads, refusals included, each under its version' do
    result = sweep.call

    expect(bodies(result)).to eq(snapshot_answers)
    expect(result.answers.values.map(&:specification).uniq).to eq(['oots-cs:v2.0'])
    expect(result).to have_attributes(own_instances: [], absences: {})
  end

  it 'asks the production instances, found under the `prod` names, and through no proxy' do
    sweep.call

    expect(resolver).to have_received(:getresources).with('fr.eb.v1.cs.prod.oots.tech.ec.europa.eu', anything).at_least(:once)
    expect(resolver).not_to have_received(:getresources).with(/\.acc\./, anything)
    expect(a_request(:get, /mandataire/)).not_to have_been_made
  end

  # Chapter 3.4 §3: each query goes to the instance its country designates.
  it 'asks the Data Service Directory of each country under its own record' do
    sweep.call

    expect(resolver).to have_received(:getresources).with('el.dsd.v1.cs.prod.oots.tech.ec.europa.eu', anything).at_least(:once)
    expect(resolver).to have_received(:getresources).with('at.dsd.v1.cs.prod.oots.tech.ec.europa.eu', anything).at_least(:once)
  end

  it 'checks every answer of the Commission against its production trust store' do
    sweep.call

    expect(CommonServicesSignature).to have_received(:new)
      .with(trust_store_path: Rails.root.join('config/certificats/services_communs_prod.pem').to_s, signer_unit: 'OOTS').at_least(:once)
    expect(CommonServicesSignature).not_to have_received(:new)
      .with(trust_store_path: Rails.root.join('config/certificats/services_communs_it_prod.pem').to_s, signer_unit: nil)
  end

  it 'asks the Data Service Directory once for each evidence type, in the country publishing it' do
    sweep.call

    expect(a_request(:get, "#{DirectorySnapshots::PRODUCTION}/dsd/rest/search")
      .with(query: hash_including('country-code' => 'EL'))).to have_been_made.twice
    expect(a_request(:get, "#{DirectorySnapshots::PRODUCTION}/dsd/rest/search")
      .with(query: hash_including('country-code' => 'FR'))).not_to have_been_made
  end

  # Chapter 3.7 §4: the page never shows them.
  it 'asks the Data Service Directory nothing for the smoke-test requirements' do
    serve_production_directories(snapshot_answers(smoke_tests: true))

    sweep.call

    expect(a_request(:get, %r{/dsd/rest/search})).not_to have_been_made
  end

  it 'keeps a type the Data Service Directory does not know, as the page states it' do
    answers = snapshot_answers(data_services: { '19f0783e' => unknown_evidence_type_answer })
    serve_production_directories(answers)

    expect(bodies(sweep.call)).to eq(answers)
  end

  it "raises on any other refusal of the deployment's Data Service Directory" do
    refused = common_services_answer('dsd_aucun_service_fr').first.sub('DSD:ERR:0001', 'DSD:ERR:0004')
    serve_production_directories(snapshot_answers(data_services: { '19f0783e' => refused }))

    expect { sweep.call }.to raise_error(CommonServicesError) { |error| expect(error.code).to eq('DSD:ERR:0004') }
  end

  # `EU` is on the code list, and no record names it in any environment.
  it 'sets aside no country that has no record and that the deployment declares nothing on' do
    stub_code_list(countries: { 'EU' => 'Union européenne', 'FR' => 'France' }, country_names: { 'EU' => 'EU', 'FR' => 'France' })
    allow(resolver).to receive(:getresources).with('eu.eb.v1.cs.prod.oots.tech.ec.europa.eu', anything).and_return([])

    expect(sweep.call.absences).to eq({})
  end

  describe 'a member state running its own instance' do
    let!(:resolver) { serve_production_directories(snapshot_answers(italy: true), italian: italian_answers) }

    # CA1, CA20: even with the proxy configured above.
    it 'resolves its production records, and asks its instance' do
      sweep.call

      expect(resolver).to have_received(:getresources).with('it.eb.v1.cs.prod.oots.tech.ec.europa.eu', anything).at_least(:once)
      expect(resolver).to have_received(:getresources).with('it.dsd.v1.cs.prod.oots.tech.ec.europa.eu', anything).at_least(:once)
      expect(a_request(:get, %r{\A#{DirectorySnapshots::ITALY}/dsd/rest/search}o)
        .with(query: hash_including('evidence-type-classification' => DirectorySnapshots::ITALIAN_TYPE))).to have_been_made.twice
    end

    # CA4, CA5: refused under `oots-cs:v2.0`, asked again under `oots-cs:v1.2`.
    it 'keeps what it answered under the version it answered under' do
      result = sweep.call

      italian = italian_answers.keys
      expect(result.answers.slice(*italian).transform_values(&:body)).to eq(italian_answers)
      expect(result.answers.slice(*italian).values.map(&:specification).uniq).to eq(['oots-cs:v1.2'])
      expect(result.own_instances).to eq(%w[IT])
    end

    it 'checks its answers against the certificate declared for its production instance' do
      sweep.call

      expect(CommonServicesSignature).to have_received(:new)
        .with(trust_store_path: Rails.root.join('config/certificats/services_communs_it_prod.pem').to_s, signer_unit: nil).at_least(:once)
    end

    # CA2, RG2: what the deployment's instance holds on it is never asked.
    it "asks the Data Service Directory nothing about the type the deployment's instance holds for it" do
      sweep.call

      expect(a_request(:get, %r{/dsd/rest/search})
        .with(query: hash_including('evidence-type-classification' => DirectorySnapshots::HOME_ITALIAN_TYPE))).not_to have_been_made
    end

    # CA10
    it 'is set aside, with what made it fail, when its Evidence Broker answers 504' do
      stub_request(:get, %r{\A#{DirectorySnapshots::ITALY}/eb/}o).to_return(status: 504)

      result = sweep.call

      expect(result.absences.keys).to eq(%w[IT])
      expect(result.absences['IT'].message).to include('servizisdg.gov.it')
      expect(bodies(result).slice(*snapshot_answers(italy: true).keys)).to eq(snapshot_answers(italy: true))
    end

    # CA17: the requirements it gave before failing are kept.
    it 'keeps its requirements when it fails on a list' do
      stub_request(:get, %r{\A#{DirectorySnapshots::ITALY}/eb/}o)
        .with(query: hash_including('requirement-id' => DirectorySnapshots::ITALIAN_ONLY_REQUIREMENT)).to_return(status: 504)

      result = sweep.call

      expect(result.absences.keys).to eq(%w[IT])
      expect(result.answers).to have_key(DirectorySnapshot::Answer.key({ queryId: EvidenceBrokerClient::REQUIREMENTS_QUERY, 'country-code': 'IT' }))
      expect(a_request(:get, %r{/dsd/rest/search}).with(query: hash_including('country-code' => 'IT'))).not_to have_been_made
    end

    # CA19
    it 'is set aside when its Data Service Directory alone answers 504' do
      stub_request(:get, %r{\A#{DirectorySnapshots::ITALY}/dsd/}o).to_return(status: 504)

      expect(sweep.call.absences.keys).to eq(%w[IT])
    end

    # RG18: a record that cannot be resolved is an instance that cannot be read.
    it 'is set aside when its record of the Evidence Broker cannot be resolved' do
      allow(resolver).to receive(:getresources).with('it.eb.v1.cs.prod.oots.tech.ec.europa.eu', anything)
        .and_raise(Resolv::ResolvTimeout, 'délai')

      result = sweep.call

      expect(result.absences.keys).to eq(%w[IT])
      expect(result.absences['IT'].message).to include('it.eb.v1.cs.prod', 'Resolv::ResolvTimeout')
      expect(result.own_instances).to eq(%w[IT])
    end

    # The deployment's instance publishes a list for it, asked of a Data
    # Service Directory that has no record either.
    it 'is set aside when it has no record while the deployment publishes something for it' do
      allow(resolver).to receive(:getresources).with(/\Ait\./, anything).and_return([])

      result = sweep.call

      expect(result.absences.keys).to eq(%w[IT])
      expect(result.absences['IT'].message).to include('it.dsd.v1.cs.prod')
    end
  end

  # CA21: Austria runs no instance of its own.
  it 'sets aside a country whose record of the Data Service Directory times out' do
    allow(resolver).to receive(:getresources).with('at.dsd.v1.cs.prod.oots.tech.ec.europa.eu', anything)
      .and_raise(Resolv::ResolvTimeout, 'délai')

    result = sweep.call

    expect(result.absences.keys).to eq(%w[AT])
    expect(result.absences['AT'].message).to include('at.dsd.v1.cs.prod')
  end

  it 'sets aside a country whose record of the Data Service Directory is missing, or refused' do
    allow(resolver).to receive(:getresources).with('at.dsd.v1.cs.prod.oots.tech.ec.europa.eu', anything).and_return([])
    allow(resolver).to receive(:getresources).with('el.dsd.v1.cs.prod.oots.tech.ec.europa.eu', anything)
      .and_return([Resolv::DNS::Resource::IN::NAPTR.new(100, 10, 'U', '', '!.*!http://clair.example/dsd/!', Resolv::DNS::Name.create('.'))])

    result = sweep.call

    expect(result.absences.keys).to eq(%w[AT EL])
    expect(result.own_instances).to eq([])
  end

  # CA11: the deployment's instance failing is never a country set aside.
  it "raises when the deployment's Data Service Directory fails for one country" do
    stub_request(:get, %r{/dsd/rest/search}).with(query: hash_including('country-code' => 'FI')).to_return(status: 504)

    expect { sweep.call }.to raise_error(CommonServicesError)
  end

  it "raises when the deployment's record of the Data Service Directory times out" do
    allow(resolver).to receive(:getresources).with('fr.dsd.v1.cs.prod.oots.tech.ec.europa.eu', anything)
      .and_raise(Resolv::ResolvTimeout, 'délai')
    stub_request(:get, %r{/dsd/rest/search}).with(query: hash_including('country-code' => 'FI')).to_return(status: 504)

    expect { sweep.call }.to raise_error(Resolv::ResolvTimeout)
  end

  # The deployment's record is cached in production: a resolver answering
  # nothing must not pass for every other country being unreadable.
  it "raises when the resolver answers nothing, the deployment's record cached" do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    %w[eb dsd].each do |service|
      Rails.cache.write("common_services/instance/fr.#{service}.v1.cs.prod.oots.tech.ec.europa.eu", "#{DirectorySnapshots::PRODUCTION}/#{service}/")
    end
    allow(resolver).to receive(:getresources).and_raise(Resolv::ResolvTimeout, 'délai')

    expect { sweep.call }.to raise_error(Resolv::ResolvTimeout)
  end

  # A country that runs its own instance and that the deployment's instance
  # declares nothing on is found through the code list alone.
  it 'raises when the code list cannot be read' do
    expect { described_class.new(country_codes: -> { [] }).call }
      .to raise_error(CommonServicesError, /Liste des codes de pays illisible/)
  end

  it "raises when the deployment's record cannot be resolved" do
    allow(resolver).to receive(:getresources).with('fr.eb.v1.cs.prod.oots.tech.ec.europa.eu', anything)
      .and_raise(Resolv::ResolvTimeout, 'délai')

    expect { sweep.call }.to raise_error(Resolv::ResolvTimeout)
  end
end
