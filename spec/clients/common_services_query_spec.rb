require 'rails_helper'

RSpec.describe CommonServicesQuery do
  subject(:query) { described_class.new(CommonServicesInstance::EVIDENCE_BROKER, instance:, signature:) }

  let(:instance) { instance_double(CommonServicesInstance, base_url: 'https://query.example/eb/') }
  let(:signature) { instance_double(CommonServicesSignature, verify!: nil) }
  let(:parser) { RequirementsResponseParser }
  let(:body_and_headers) { common_services_answer('eb_requirements_fr') }
  let(:body) { body_and_headers.first }
  let(:headers) { body_and_headers.last }

  def stub_directory(status: 200, answer: body, sent: headers)
    stub_request(:get, 'https://query.example/eb/rest/search')
      .with(query: { queryId: 'une-requête' })
      .to_return(status:, body: answer, headers: sent)
  end

  def search = query.search({ queryId: 'une-requête' }, parser:)

  it 'asks the search endpoint of the instance the DNS named' do
    stubbed = stub_directory

    search

    expect(stubbed).to have_been_requested
  end

  # Chapter 3.6.2 makes both mandatory, and the version header is what gets a
  # v2.0 answer rather than the v1.0 shape the service falls back to.
  it 'announces the media type and the version it expects' do
    stub_directory

    search

    expect(a_request(:get, 'https://query.example/eb/rest/search').with(
      query: { queryId: 'une-requête' },
      headers: { 'Accept' => 'application/x-ebrs+xml', 'Accept-Version' => 'oots-cs:v2.0' },
    )).to have_been_made
  end

  it 'checks the signature of what it received, before anything reads it' do
    stub_directory

    search

    expect(signature).to have_received(:verify!)
      .with(body:, digest: headers['digest'], signature: headers['oots-response-sig'])
  end

  # The verification raises, and nothing must turn that into a usable answer.
  it 'lets a failed verification through rather than returning the answer' do
    stub_directory
    allow(signature).to receive(:verify!).and_raise(CommonServicesError, 'Signature invalide.')

    expect { search }.to raise_error(CommonServicesError, /Signature invalide/)
  end

  it 'reports an unreachable directory as a directory failure, not as a raw HTTP error' do
    stub_directory(status: 502, answer: 'Bad Gateway')

    expect { search }.to raise_error(CommonServicesError, /Annuaire injoignable/)
  end

  # Chapter 3.6.2 §2.5: « clients shall examine the HTTP response body text if
  # present irrespective of HTTP status code ».
  it 'reads a refusal that arrives with a status other than 200, its signature checked' do
    refused, refused_headers = common_services_answer('eb_requirements_empty')
    stub_directory(status: 400, answer: refused, sent: refused_headers)

    expect { search }.to raise_error(CommonServicesError, /EB:ERR:0001/)
    expect(signature).to have_received(:verify!)
      .with(body: refused, digest: refused_headers['digest'], signature: refused_headers['oots-response-sig'])
  end

  it 'reports a body that is no RegRep answer as an outage, whatever its markup' do
    stub_directory(status: 400, answer: '<html><body>Bad Request</body></html>')

    expect { search }.to raise_error(CommonServicesError, /Annuaire injoignable/)
    expect(signature).not_to have_received(:verify!)
  end

  # A success arriving under an error status is no answer to serve, let alone
  # to cache for the whole freshness window.
  it 'reports an answer claiming success under an error status as an outage' do
    stub_directory(status: 500)

    expect { search }.to raise_error(CommonServicesError, /Annuaire injoignable/)
  end

  # Chapter 3.4 §3: the instance is the one the `country-code` of the query
  # designates, and its answer is verified against that instance's own
  # certificates. Only the address the DNS would give is doubled.
  describe 'the instance a query is asked of' do
    subject(:query) { described_class.new(CommonServicesInstance::EVIDENCE_BROKER) }

    let(:asked) { { queryId: 'une-requête', 'country-code': 'IT' } }

    before do
      allow(CommonServicesInstance).to receive(:new).and_wrap_original do |original, service, **options|
        original.call(service, **options).tap do |instance|
          allow(instance).to receive(:base_url).and_return("https://#{instance.name}/")
        end
      end
    end

    def stub_italy(fixture)
      answer, sent = common_services_answer(fixture)
      stub_request(:get, 'https://it.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search')
        .with(query: { queryId: 'une-requête', 'country-code' => 'IT' })
        .to_return(status: 400, body: answer, headers: sent)
    end

    it 'is the instance of the country the query names, which still receives that country' do
      stubbed = stub_italy('eb_version_refusal_it')

      expect { query.search(asked, parser:) }.to raise_error(CommonServicesError)
      expect(stubbed).to have_been_requested.at_least_once
    end

    it 'is the record of that environment when one is given' do
      stubbed = stub_request(:get, 'https://it.eb.v1.cs.prod.oots.tech.ec.europa.eu/rest/search')
        .with(query: { queryId: 'une-requête', 'country-code' => 'IT' }).to_return(body:, headers:)
      production = described_class.new(CommonServicesInstance::EVIDENCE_BROKER, environment: CommonServicesInstance::PRODUCTION,
        signature: instance_double(CommonServicesSignature, verify!: nil))

      production.search(asked, parser:)

      expect(stubbed).to have_been_requested
    end

    it "is the deployment's own when the query names no country" do
      stubbed = stub_request(:get, 'https://fr.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search')
        .with(query: { queryId: 'une-requête' }).to_return(body:, headers:)

      query.search({ queryId: 'une-requête' }, parser:)

      expect(stubbed).to have_been_requested
    end

    # Italy refuses the interface `oots-cs:v2.0` on acceptance, by a 400 under
    # its own EdDSA signature, which announces no version.
    it "hands back Italy's signed refusal as a refusal, not as an outage" do
      stub_italy('eb_version_refusal_it')

      expect { query.search(asked, parser:) }
        .to raise_error(CommonServicesError) { |error| expect(error.code).to eq('EB:ERR:0003') }
    end

    it 'refuses an answer the Commission signed when it comes back for Italy' do
      stub_request(:get, 'https://it.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search')
        .with(query: { queryId: 'une-requête', 'country-code' => 'IT' }).to_return(body:, headers:)

      expect { query.search(asked, parser:) }.to raise_error(CommonServicesError, /truststore/)
    end

    it 'refuses an answer Italy signed when it comes back for France' do
      answer, sent = common_services_answer('eb_version_refusal_it')
      stub_request(:get, 'https://fr.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search')
        .with(query: { queryId: 'une-requête', 'country-code' => 'FR' })
        .to_return(status: 400, body: answer, headers: sent)

      expect { query.search({ queryId: 'une-requête', 'country-code': 'FR' }, parser:) }
        .to raise_error(CommonServicesError, /truststore/)
    end

    it 'caches nothing an altered signature carried' do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      answer, sent = common_services_answer('eb_version_refusal_it')
      header, _, signed = sent['oots-response-sig'].split('.')
      flipped = signed.sub(/\A./) { |first| first == 'A' ? 'B' : 'A' }
      stubbed = stub_request(:get, 'https://it.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search')
        .with(query: { queryId: 'une-requête', 'country-code' => 'IT' })
        .to_return(status: 400, body: answer, headers: sent.merge('oots-response-sig' => "#{header}..#{flipped}"))

      2.times { expect { query.search(asked, parser:) }.to raise_error(CommonServicesError, /Signature invalide/) }

      expect(stubbed).to have_been_requested.twice
    end

    # The pages of the administration space ask several countries through one
    # object: each answer is verified against its own instance's certificates.
    it 'verifies each country against its own certificates, through one object' do
      stub_italy('eb_version_refusal_it')
      stub_request(:get, 'https://fr.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search')
        .with(query: { queryId: 'une-requête', 'country-code' => 'FR' }).to_return(body:, headers:)
      french = { queryId: 'une-requête', 'country-code': 'FR' }

      expect { query.search(asked, parser:) }.to raise_error(CommonServicesError) { |e| expect(e.code).to eq('EB:ERR:0003') }
      expect(query.search(french, parser:).requirements).to be_present
      expect { query.search(asked, parser:) }.to raise_error(CommonServicesError) { |e| expect(e.code).to eq('EB:ERR:0003') }
    end

    it 'reads, without the cache, from the instance of the country named' do
      stub_italy('eb_version_refusal_it')

      expect(query.read(asked)).to eq(common_services_answer('eb_version_refusal_it').first)
    end

    it 'refuses a refusal under an error status that carries no signature' do
      answer, = common_services_answer('eb_version_refusal_it')
      stub_request(:get, 'https://it.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search')
        .with(query: { queryId: 'une-requête', 'country-code' => 'IT' })
        .to_return(status: 400, body: answer, headers: { 'content-type' => 'application/xml' })

      expect { query.search(asked, parser:) }.to raise_error(CommonServicesError, /empreinte annoncée ne couvre pas/)
    end

    it 'asks no instance at all for a country without a record' do
      allow(CommonServicesInstance).to receive(:new).and_call_original
      allow(Resolv::DNS).to receive(:open).and_return([])

      expect { query.search({ queryId: 'une-requête', 'country-code': 'XX' }, parser:) }
        .to raise_error(CommonServicesError, /xx\.eb\.v1\.cs\.acc/)
      expect(a_request(:get, /.*/)).not_to have_been_made
    end
  end

  # Chapter 3.6.2 §2.6 has an instance refuse the versions it does not support,
  # and is silent on what the client does next: Italy's acceptance instance
  # refuses `oots-cs:v2.0` and answers `oots-cs:v1.2`, and is asked again under
  # it, once. Every answer here is captured and verified for real against the
  # certificate declared for Italy.
  describe 'the interface an instance refusing the 2.0 is asked again under' do
    include ActiveSupport::Testing::TimeHelpers

    subject(:query) { described_class.new(CommonServicesInstance::EVIDENCE_BROKER) }

    let(:parser) { EvidenceTypesResponseParser }
    let(:asked) { { queryId: 'une-requête', 'country-code': 'IT' } }
    let(:italian_search) { 'https://it.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search' }

    before do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      allow(CommonServicesInstance).to receive(:new).and_wrap_original do |original, service, **options|
        original.call(service, **options).tap do |instance|
          allow(instance).to receive(:base_url).and_return("https://#{instance.name}/")
        end
      end
    end

    def answer_under(version, fixture, url: italian_search, country: 'IT', status: 200)
      body, sent = block_given? ? yield(*common_services_answer(fixture)) : common_services_answer(fixture)
      stub_request(:get, url)
        .with(query: { queryId: 'une-requête', 'country-code' => country }, headers: { 'Accept-Version' => version })
        .to_return(status:, body:, headers: sent)
    end

    def asked_under(version, url: italian_search)
      a_request(:get, url).with(query: hash_including({}), headers: { 'Accept-Version' => version })
    end

    def refusing_the_2_0 = answer_under('oots-cs:v2.0', 'eb_version_refusal_it', status: 400)

    def answering_the_1_2 = answer_under('oots-cs:v1.2', 'eb_evidence_types_it_v12')

    # CA1: the 2.0 alone, never a list, which Italy refuses too.
    it 'asks under the 2.0 alone an instance nothing is retained for' do
      answer_under('oots-cs:v2.0', 'eb_requirements_fr', url: 'https://fr.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search',
        country: 'FR')

      query.search({ queryId: 'une-requête', 'country-code': 'FR' }, parser: RequirementsResponseParser)

      expect(asked_under('oots-cs:v2.0', url: 'https://fr.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search')).to have_been_made.once
    end

    # OOTS-376: the unit the instance asks of its signer travels with its store.
    it "verifies each instance's answers against its store and the unit it asks" do
      allow(CommonServicesSignature).to receive(:new).and_call_original
      answer_under('oots-cs:v2.0', 'eb_requirements_fr', url: 'https://fr.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search',
        country: 'FR')
      refusing_the_2_0
      answering_the_1_2

      query.search({ queryId: 'une-requête', 'country-code': 'FR' }, parser: RequirementsResponseParser)
      query.search(asked, parser:)

      expect(CommonServicesSignature).to have_received(:new)
        .with(trust_store_path: Rails.root.join('config/certificats/services_communs_acc.pem').to_s, signer_unit: 'OOTS')
      expect(CommonServicesSignature).to have_received(:new)
        .with(trust_store_path: Rails.root.join('config/certificats/services_communs_it_acc.pem').to_s, signer_unit: nil)
    end

    # CA2, CA9: the same address, the same parameters, the 1.2; the caller
    # receives what that answer publishes.
    it 'asks the same question again under the 1.2, and hands back what that answer publishes' do
      refusing_the_2_0
      answering_the_1_2

      read = query.search(asked, parser:)

      expect(asked_under('oots-cs:v2.0')).to have_been_made.once
      expect(asked_under('oots-cs:v1.2')).to have_been_made.once
      expect(read.evidence_types.map(&:id))
        .to eq(['https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/IT/e048a958-8adc-11ee-b9d1-0242ac120002'])
    end

    # OOTS-337: the refusal, then the answer that followed it.
    it 'tells its recorder each body it read, with the version it was answered under, before parsing it' do
      refusing_the_2_0
      answering_the_1_2
      told = []
      recording = described_class.new(CommonServicesInstance::EVIDENCE_BROKER, recorder: ->(*args) { told << args })

      recording.search(asked, parser:)

      expect(told.map { |parameters, body, version| [parameters, body[/EB:ERR:0003/], version] }).to eq([
        [asked, 'EB:ERR:0003', 'oots-cs:v2.0'], [asked, nil, 'oots-cs:v1.2'],
      ])
    end

    # CA2, for the other service.
    it 'does the same for the Data Service Directory' do
      directory = described_class.new(CommonServicesInstance::DATA_SERVICE_DIRECTORY)
      url = 'https://it.dsd.v1.cs.acc.oots.tech.ec.europa.eu/rest/search'
      answer_under('oots-cs:v2.0', 'dsd_version_refusal_it', url:, status: 400)
      answer_under('oots-cs:v1.2', 'dsd_data_services_it_v12', url:)

      read = directory.search(asked, parser: DataServicesResponseParser)

      expect(read.data_services.size).to eq(1)
      expect(asked_under('oots-cs:v1.2', url:)).to have_been_made.once
    end

    # CA3: only a refusal whose signature checked out is one.
    it 'asks nothing more when the refusal fails its signature' do
      answer_under('oots-cs:v2.0', 'eb_version_refusal_it', status: 400) do |body, sent|
        header, _, signed = sent['oots-response-sig'].split('.')
        [body, sent.merge('oots-response-sig' => "#{header}..#{signed.sub(/\A./) { |c| c == 'A' ? 'B' : 'A' }}")]
      end

      expect { query.search(asked, parser:) }.to raise_error(CommonServicesError, /Signature invalide/)
      expect(asked_under('oots-cs:v1.2')).not_to have_been_made
    end

    # CA4: another refusal, or an outage, is no refusal of the version.
    it 'asks nothing more on a refusal by another code' do
      stub_request(:get, 'https://fr.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search')
        .with(query: { queryId: 'une-requête', 'country-code' => 'FR' })
        .to_return(body: common_services_answer('eb_requirements_empty').first, headers: common_services_answer('eb_requirements_empty').last)
      allow(CommonServicesSignature).to receive(:new).and_return(instance_double(CommonServicesSignature, verify!: true))

      expect { query.search({ queryId: 'une-requête', 'country-code': 'FR' }, parser:) }
        .to raise_error(CommonServicesError) { |error| expect(error.code).to eq('EB:ERR:0001') }
      expect(a_request(:get, 'https://fr.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search').with(query: hash_including({})))
        .to have_been_made.once
    end

    it 'asks nothing more when the instance is down' do
      stub_request(:get, italian_search).with(query: hash_including({})).to_return(status: 502, body: 'Bad Gateway')

      expect { query.search(asked, parser:) }.to raise_error(CommonServicesError, /Annuaire injoignable/)
      expect(asked_under('oots-cs:v1.2')).not_to have_been_made
    end

    # CA5: the 1.2 is the only earlier line this repository speaks.
    it 'asks under no version but the 1.2' do
      refusing_the_2_0
      answering_the_1_2

      query.search(asked, parser:)

      expect(asked_under('oots-cs:v1.0')).not_to have_been_made
      expect(asked_under('oots-cs:v1.1')).not_to have_been_made
    end

    # CA6: kept for the freshness of an answer, then the 2.0 again. Another
    # question, so that the cache cannot answer it.
    it 'goes straight to the 1.2 for as long as an answer is cached, then back to the 2.0' do
      refusing_the_2_0
      answering_the_1_2
      query.search(asked, parser:)
      other = asked.merge('requirement-id': 'une-autre')
      stub_request(:get, italian_search).with(query: hash_including('requirement-id' => 'une-autre'))
        .to_return(body: common_services_answer('eb_evidence_types_it_v12').first,
          headers: common_services_answer('eb_evidence_types_it_v12').last)

      query.search(other, parser:)
      travel(CommonServicesQuery::CACHE_DURATION + 1.second) do
        expect { described_class.new(CommonServicesInstance::EVIDENCE_BROKER).search(other, parser:) }
          .to raise_error(CommonServicesError, /oots-cs:v1.2.*oots-cs:v2.0/)
      end

      expect(asked_under('oots-cs:v1.2')).to have_been_made.twice
      expect(asked_under('oots-cs:v2.0')).to have_been_made.twice
    end

    # CA7: per service and address.
    it 'keeps the 1.2 for that instance alone' do
      refusing_the_2_0
      answering_the_1_2
      query.search(asked, parser:)
      french = answer_under('oots-cs:v2.0', 'eb_requirements_fr', url: 'https://fr.eb.v1.cs.acc.oots.tech.ec.europa.eu/rest/search',
        country: 'FR')
      italian_directory = answer_under('oots-cs:v2.0', 'dsd_version_refusal_it', url: 'https://it.dsd.v1.cs.acc.oots.tech.ec.europa.eu/rest/search',
        status: 400)
      answer_under('oots-cs:v1.2', 'dsd_data_services_it_v12', url: 'https://it.dsd.v1.cs.acc.oots.tech.ec.europa.eu/rest/search')

      query.search({ queryId: 'une-requête', 'country-code': 'FR' }, parser: RequirementsResponseParser)
      described_class.new(CommonServicesInstance::DATA_SERVICE_DIRECTORY).search(asked, parser: DataServicesResponseParser)

      expect(french).to have_been_made.once
      expect(italian_directory).to have_been_made.once
    end

    # CA8: once, and the second refusal is the caller's, nothing retained.
    it 'hands back the refusal the second question received, and retains nothing' do
      answer_under('oots-cs:v2.0', 'dsd_version_refusal_it', url: 'https://it.dsd.v1.cs.acc.oots.tech.ec.europa.eu/rest/search',
        status: 400)
      answer_under('oots-cs:v1.2', 'dsd_parameters_v12_it', url: 'https://it.dsd.v1.cs.acc.oots.tech.ec.europa.eu/rest/search',
        status: 400)
      directory = described_class.new(CommonServicesInstance::DATA_SERVICE_DIRECTORY)

      expect { directory.search(asked, parser: DataServicesResponseParser) }
        .to raise_error(CommonServicesError, /Bad Query Parameters|query parameters/) { |error| expect(error.code).to eq('DSD:ERR:0003') }
      expect { directory.search(asked, parser: DataServicesResponseParser) }.to raise_error(CommonServicesError)

      expect(asked_under('oots-cs:v2.0', url: 'https://it.dsd.v1.cs.acc.oots.tech.ec.europa.eu/rest/search')).to have_been_made.twice
    end

    # RG6: a refusal by another code is an answer understood.
    it 'retains the 1.2 on a refusal by another code' do
      refusing_the_2_0
      answer_under('oots-cs:v1.2', 'eb_no_type_it_v12')

      2.times { expect { query.search(asked, parser:) }.to raise_error(CommonServicesError) { |e| expect(e.code).to eq('EB:ERR:0001') } }

      expect(asked_under('oots-cs:v2.0')).to have_been_made.once
    end

    # CA11: refused for its digest, neither cached nor retained.
    it 'caches and retains nothing of a 1.2 answer whose body was altered' do
      refusing_the_2_0
      answer_under('oots-cs:v1.2', 'eb_evidence_types_it_v12') { |body, sent| [body.sub('Certificato', 'Certificata'), sent] }

      2.times { expect { query.search(asked, parser:) }.to raise_error(CommonServicesError) { |e| expect(e.code).to be_nil } }

      expect(asked_under('oots-cs:v2.0')).to have_been_made.twice
      expect(asked_under('oots-cs:v1.2')).to have_been_made.twice
    end

    # CA12: an answer cached under one version is not read back under the other.
    it 'reads back from the cache only under the version the answer came in' do
      refusing_the_2_0
      answering_the_1_2
      query.search(asked, parser:)
      Rails.cache.delete_matched(%r{\Acommon_services/specification/})

      expect { query.search(asked, parser:) }.not_to raise_error
      expect(asked_under('oots-cs:v2.0')).to have_been_made.twice
    end

    it 'says which version each instance answered in' do
      refusing_the_2_0
      answering_the_1_2
      query.search(asked, parser:)

      expect(query.answered_under('country-code' => 'IT')).to eq('oots-cs:v1.2')
      expect(query.answered_under('country-code' => 'FR')).to eq('oots-cs:v2.0')
      expect(query.answered_under({})).to eq('oots-cs:v2.0')
    end

    # The page loads after the first read their answer from the cache.
    it 'says the same of an answer read back from the cache' do
      refusing_the_2_0
      answering_the_1_2
      query.search(asked, parser:)
      again = described_class.new(CommonServicesInstance::EVIDENCE_BROKER)

      again.search(asked, parser:)

      expect(again.answered_under('country-code' => 'IT')).to eq('oots-cs:v1.2')
      expect(asked_under('oots-cs:v1.2')).to have_been_made.once
    end
  end

  # The answer is parsed once, by the caller's own parser, and handed back read.
  it 'returns the answer already read by the parser it was given' do
    stub_directory

    expect(search).to be_a(RequirementsResponseParser)
    expect(search.requirements).to be_present
  end

  # The test environment runs on a null store, so caching has to be given a
  # real one here: three of these calls sit on the path of every evidence
  # request, and what the cache does with them is not incidental.
  describe 'the cache' do
    before { allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new) }

    it 'asks the directory once for the same question' do
      stubbed = stub_directory

      2.times { search }

      expect(stubbed).to have_been_requested.once
    end

    # What a copy of the production directories keeps is what they answer now.
    it 'reads past it, and writes nothing to it, when asked for the answer itself' do
      stubbed = stub_directory

      search
      2.times { query.read({ queryId: 'une-requête' }) }

      expect(stubbed).to have_been_requested.times(3)
      expect(query.read({ queryId: 'une-requête' })).to eq(body)
    end

    # A key that did not depend on the parameters would hand one country the
    # provider of another, and nothing would say so.
    it 'keeps two queries apart when only their parameters differ' do
      first = stub_directory
      second = stub_request(:get, 'https://query.example/eb/rest/search')
        .with(query: { queryId: 'une-autre' })
        .to_return(body:, headers:)

      search
      query.search({ queryId: 'une-autre' }, parser:)

      expect(first).to have_been_requested.once
      expect(second).to have_been_requested.once
    end

    # Otherwise a passing outage would freeze for the whole of the cache
    # duration, and a refused signature would look like a cached answer.
    it 'caches nothing when the signature is refused' do
      stubbed = stub_directory
      allow(signature).to receive(:verify!).and_raise(CommonServicesError, 'Signature invalide.')

      2.times { expect { search }.to raise_error(CommonServicesError) }

      expect(stubbed).to have_been_requested.twice
    end

    # A refusal arrives with the same 200 and the same valid signature as an
    # answer. Cached, a directory's passing failure would go on being served
    # long after it recovered, and no log would say the answer came from here.
    it 'caches nothing when the directory refuses' do
      refused, refused_headers = common_services_answer('eb_requirements_empty')
      stubbed = stub_directory(answer: refused, sent: refused_headers)

      2.times { expect { search }.to raise_error(CommonServicesError, /EB:ERR:0001/) }

      expect(stubbed).to have_been_requested.twice
    end

    it 'parses a cached answer only once' do
      stub_directory
      allow(Nokogiri).to receive(:XML).and_call_original

      read = Array.new(2) { search.requirements.map(&:id) }

      expect(Nokogiri).to have_received(:XML).once
      expect(read.last).to eq(read.first).and(be_present)
    end

    # Each parser read back from the cache answers what it read, without the
    # document it read it from.
    it 'serves each parser as it read the answer' do
      types, types_headers = common_services_answer('eb_evidence_types_fi')
      stubbed = stub_directory(answer: types, sent: types_headers)
      first = query.search({ queryId: 'une-requête' }, parser: EvidenceTypesResponseParser)
      allow(Nokogiri).to receive(:XML).and_call_original

      again = query.search({ queryId: 'une-requête' }, parser: EvidenceTypesResponseParser)

      expect(stubbed).to have_been_requested.once
      expect(Nokogiri).not_to have_received(:XML)
      expect(again.evidence_types.map(&:id)).to eq(first.evidence_types.map(&:id))
      expect(again.evidence_type_lists.map(&:id)).to eq(first.evidence_type_lists.map(&:id))
      expect(again.requirement.id).to eq(first.requirement.id)
    end

    it 'serves the providers a Data Service Directory answer named' do
      services, services_headers = common_services_answer('dsd_data_services_fi')
      stubbed = stub_directory(answer: services, sent: services_headers)
      first = query.search({ queryId: 'une-requête' }, parser: DataServicesResponseParser).providers

      again = query.search({ queryId: 'une-requête' }, parser: DataServicesResponseParser).providers

      expect(stubbed).to have_been_requested.once
      expect(again.map(&:identifier)).to eq(first.map(&:identifier)).and(be_present)
    end

    # The store of production keeps its entries on disk, read back by another
    # process than the one that wrote them.
    it 'reads back from a file store what an earlier query wrote' do
      Dir.mktmpdir do |directory|
        allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::FileStore.new(directory))
        stubbed = stub_directory
        first = search.requirements.map(&:id)
        allow(Nokogiri).to receive(:XML).and_call_original

        again = described_class.new(CommonServicesInstance::EVIDENCE_BROKER, instance:, signature:)
          .search({ queryId: 'une-requête' }, parser:).requirements.map(&:id)

        expect(stubbed).to have_been_requested.once
        expect(Nokogiri).not_to have_received(:XML)
        expect(again).to eq(first)
      end
    end

    # What a deployment leaves on disk may no longer load: a class renamed
    # since, or a file cut short. The store reads it as a miss.
    it 'asks again over an entry it cannot load' do
      Dir.mktmpdir do |directory|
        allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::FileStore.new(directory))
        stubbed = stub_directory
        search
        entry = Dir.glob("#{directory}/**/*").select { |path| File.file?(path) }.sole

        ["\x04\bo:\x0EGoneClass\x00", "\x04\b"].each do |unloadable|
          File.binwrite(entry, unloadable)

          expect(search.requirements).to be_present
        end
        expect(stubbed).to have_been_requested.times(3)
      end
    end

    it 'asks every time under the store of the tests, which keeps nothing' do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::NullStore.new)
      stubbed = stub_directory

      2.times { described_class.new(CommonServicesInstance::EVIDENCE_BROKER, instance:, signature:).search({ queryId: 'une-requête' }, parser:) }

      expect(stubbed).to have_been_requested.twice
    end

    # The key says what an entry should be, not what it is: one that is not the
    # parser asked for is not trusted, and is written over once answered.
    it 'asks again over an entry it did not write, and writes over it' do
      stubbed = stub_directory
      keys = []
      allow(Rails.cache).to receive(:write).and_wrap_original { |write, key, *rest, **options| write.call(key, *rest, **options).tap { keys << key } }
      search
      key = keys.first

      [body, Object.new, DataServicesResponseParser.allocate].each do |foreign|
        Rails.cache.write(key, foreign)

        expect(search.requirements).to be_present
        expect(Rails.cache.read(key)).to be_a(parser)
      end
      expect(stubbed).to have_been_requested.times(4)
    end

    it 'keeps entries apart by the format of what it reads' do
      stubbed = stub_directory
      search

      stub_const('RequirementsResponseParser::READING_FORMAT', CommonServicesResponseParser::READING_FORMAT + 1)
      search

      expect(stubbed).to have_been_requested.twice
    end

    # Observing call counts within one example says nothing about how long the
    # entry lives: a freshness of zero would pass every other example here.
    it 'writes the answer with the freshness the deployment configured' do
      stub_directory
      allow(Rails.cache).to receive(:write).and_call_original

      search

      expect(Rails.cache).to have_received(:write)
        .with(anything, anything, hash_including(expires_in: CommonServicesQuery::CACHE_DURATION))
    end

    # The Evidence Broker answers both its queries at one address, so the same
    # parameters can reach two parsers: without the parser in the key, one
    # would read back what the other cached.
    it 'keeps entries apart by the parser that will read them back' do
      stub_directory
      search

      types, types_headers = common_services_answer('eb_evidence_types_fr')
      stub_directory(answer: types, sent: types_headers)
      query.search({ queryId: 'une-requête' }, parser: EvidenceTypesResponseParser)
      search

      expect(a_request(:get, 'https://query.example/eb/rest/search')
        .with(query: { queryId: 'une-requête' })).to have_been_made.twice
    end

    # A cache is an optimisation: one that cannot be written must not cost the
    # answer that was already obtained.
    it 'still answers when the store refuses the write' do
      stub_directory
      allow(Rails.cache).to receive(:write).and_raise(Errno::ENOSPC)

      expect(search.requirements).to be_present
    end

    # The directory answering differently the second time is what tells a
    # cached answer from one merely fetched again.
    it 'serves what it cached, not what the directory says next' do
      stub_directory
      first = search.requirements.map(&:id)

      other, other_headers = common_services_answer('eb_evidence_types_fr')
      stub_directory(answer: other, sent: other_headers)

      expect(search.requirements.map(&:id)).to eq(first)
    end

    # What a submission would replace is read as it is now: an answer an hour
    # old would make a difference France submits blind on.
    it 'asks the directory every time when made fresh, the cache warm or not' do
      stubbed = stub_directory
      search

      other, other_headers = common_services_answer('eb_evidence_types_fr')
      stub_directory(answer: other, sent: other_headers)
      fresh = described_class.new(CommonServicesInstance::EVIDENCE_BROKER, instance:, signature:, fresh: true)

      read = Array.new(2) { fresh.search({ queryId: 'une-requête' }, parser:).requirements.map(&:id) }

      expect(stubbed).to have_been_requested.times(3)
      expect(read).to all(eq(parser.new(other).requirements.map(&:id)))
    end
  end
end
