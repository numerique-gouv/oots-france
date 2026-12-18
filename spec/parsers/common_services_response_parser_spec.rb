require 'rails_helper'

RSpec.describe CommonServicesResponseParser do
  # Both services answer 200 whatever happens, and chapter 3.6.2 requires the
  # body to be read regardless of the HTTP code: the status attribute is the
  # only thing that says whether the query succeeded.
  it 'reads the refusal from the document rather than from the transport' do
    body = common_services_answer('eb_requirements_empty').first

    expect { described_class.new(body) }
      .to raise_error(CommonServicesError, /EB:ERR:0001.*result set is empty/)
  end

  it 'carries the code so a refusal can be told from an outage' do
    body = common_services_answer('dsd_no_service_fr').first

    described_class.new(body)
  rescue CommonServicesError => e
    expect(e.code).to eq('DSD:ERR:0001')
  end

  # `CommonServicesQuery` caches the parser through `Marshal`, which refuses a
  # Nokogiri node.
  {
    RequirementsResponseParser => ['eb_requirements_fr', ->(read) { read.requirements.map(&:id) }],
    EvidenceTypesResponseParser => ['eb_evidence_types_fi',
                                    ->(read) { [read.evidence_types.map(&:id), read.evidence_type_lists.map(&:id), read.requirement.id] }],
    DataServicesResponseParser => ['dsd_data_services_fi', ->(read) { read.providers.map(&:identifier) }],
  }.each do |parser, (fixture, readings)|
    it "lets #{parser} survive serialisation, its readings kept and its document dropped" do
      read = parser.new(common_services_answer(fixture).first)

      copy = Marshal.load(Marshal.dump(read))

      expect(readings.call(copy)).to eq(readings.call(read))
      expect(copy.instance_variable_defined?(:@response)).to be(false)
    end
  end

  it 'accepts a successful answer' do
    body = common_services_answer('eb_requirements_fr').first

    expect { described_class.new(body) }.not_to raise_error
  end

  it 'refuses an answer that does not echo the version we asked for' do
    body = common_services_answer('eb_requirements_fr').first

    expect { described_class.new(body.sub('oots-cs:v2.0', 'oots-cs:v1.0')) }
      .to raise_error(CommonServicesError, /a répondu en oots-cs:v1.0/)
  end

  # No slot at all is the v1.0 shape, which is what a service answers when no
  # `Accept-Version` reaches it. Unchecked, it would read as a success whose
  # slots are all missing — an empty answer rather than a version nobody agreed.
  it 'refuses an answer carrying no version at all, as the v1.0 shape does' do
    body = common_services_answer('eb_requirements_fr').first
      .sub(%r{<rim:Slot name="SpecificationIdentifier">.*?</rim:Slot>}m, '')

    expect { described_class.new(body) }.to raise_error(CommonServicesError, /une version sans nom/)
  end

  # Chapter 3.6.2 §2.6 does not say what version a refusal of the versions asked
  # for announces, and Italy's announces none: it stands by its code.
  it 'reads a refusal announcing no version by its code' do
    body = common_services_answer('dsd_version_refusal_it').first

    expect { described_class.new(body) }
      .to raise_error(CommonServicesError) { |error| expect(error.code).to eq('DSD:ERR:0003') }
  end

  it 'refuses a refusal announcing another version, as not ours to read' do
    body = common_services_answer('eb_requirements_empty').first.sub('oots-cs:v2.0', 'oots-cs:v1.0')

    expect { described_class.new(body) }
      .to raise_error(CommonServicesError, /a répondu en oots-cs:v1.0/) { |error| expect(error.code).to be_nil }
  end

  # Asked under the fallback, an answer must announce the fallback: chapter
  # 3.6.2 §2.6 has the slot « declare the returned version ».
  describe 'under the version an instance refusing the 2.0 is asked again under' do
    let(:fallback) { CommonServicesSpecification::FALLBACK }

    it 'reads an answer announcing it' do
      body = common_services_answer('eb_evidence_types_it_v12').first

      expect { described_class.new(body, specification: fallback) }.not_to raise_error
    end

    # CA10
    it 'refuses a success announcing the 2.0, naming the 1.2 as expected' do
      body = common_services_answer('eb_requirements_fr').first

      expect { described_class.new(body, specification: fallback) }
        .to raise_error(CommonServicesError, /a répondu en oots-cs:v2.0, et non en oots-cs:v1.2/)
    end

    it 'refuses a success announcing nothing' do
      body = common_services_answer('eb_evidence_types_it_v12').first
        .sub(%r{<rim:Slot name="SpecificationIdentifier">.*?</rim:Slot>}m, '')

      expect { described_class.new(body, specification: fallback) }
        .to raise_error(CommonServicesError, /une version sans nom, et non en oots-cs:v1.2/)
    end

    # CA25
    it 'reads a refusal announcing it by its code' do
      body = common_services_answer('dsd_no_service_it_v12').first

      expect { described_class.new(body, specification: fallback) }
        .to raise_error(CommonServicesError) { |error| expect(error.code).to eq('DSD:ERR:0001') }
    end

    it 'reads a refusal announcing nothing by its code' do
      body = common_services_answer('dsd_version_refusal_it').first

      expect { described_class.new(body, specification: fallback) }
        .to raise_error(CommonServicesError) { |error| expect(error.code).to eq('DSD:ERR:0003') }
    end

    it 'refuses a refusal announcing the 2.0, naming the 1.2 as expected' do
      body = common_services_answer('dsd_no_service_it_v12').first.sub('oots-cs:v1.2', 'oots-cs:v2.0')

      expect { described_class.new(body, specification: fallback) }
        .to raise_error(CommonServicesError, /et non en oots-cs:v1.2/) { |error| expect(error.code).to be_nil }
    end

    it 'refuses under the 2.0 an answer announcing the 1.2' do
      body = common_services_answer('eb_evidence_types_it_v12').first

      expect { described_class.new(body) }.to raise_error(CommonServicesError, /a répondu en oots-cs:v1.2/)
    end
  end

  describe '.refusal?' do
    it 'is a RegRep refusal' do
      expect(described_class.refusal?(common_services_answer('eb_version_refusal_it').first)).to be(true)
    end

    it 'is not an answer claiming success' do
      expect(described_class.refusal?(common_services_answer('eb_requirements_fr').first)).to be(false)
    end

    it 'is not a page of HTML' do
      expect(described_class.refusal?('<html><body>Bad Gateway</body></html>')).to be(false)
    end
  end

  # Only the Evidence Broker makes `code` optional, so a refusal can legitimately
  # arrive without one and the message has to carry the whole meaning.
  it 'says what it can when the refusal carries no code' do
    body = common_services_answer('eb_requirements_empty').first.sub(/ code="[^"]*"/, '')

    expect { described_class.new(body) }.to raise_error(CommonServicesError, /result set is empty/)
  end

  # Neither is mandated by every service, and a refusal that names nothing at
  # all would otherwise reach the caller as an empty message.
  it 'falls back on the exception itself when it names nothing' do
    body = common_services_answer('eb_requirements_empty').first
      .sub(/ code="[^"]*"/, '').sub(/ message="[^"]*"/, '')

    expect { described_class.new(body) }.to raise_error(CommonServicesError, /L'annuaire a refusé : .*Exception/m)
  end

  it 'refuses something that is not a QueryResponse at all' do
    expect { described_class.new('<html><body>502 Bad Gateway</body></html>') }
      .to raise_error(CommonServicesError, /pas une QueryResponse/)
  end
end
