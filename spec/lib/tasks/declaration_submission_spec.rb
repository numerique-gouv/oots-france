require 'rails_helper'
require 'rake'

RSpec.describe 'declaration:submission' do
  subject(:run) do
    task = Rake::Task['declaration:submission']
    task.reenable
    task.invoke(*file)
  end

  let(:directory) { Pathname(Dir.mktmpdir) }
  let(:file) { directory.join('soumission.xml').to_s }
  let(:answers) { french_answers }
  let(:namespaces) { OotsNamespaces::NAMESPACES }

  before(:context) { Rails.application.load_tasks unless Rake::Task.task_defined?('declaration:submission') }

  before do
    reading = french_directories(answers)
    allow(Directories::FrenchDeclaration).to receive(:new).and_return(reading)
  end

  after { FileUtils.remove_entry(directory) }

  it 'writes the combined submission of what the directories publish, each object under an id its associations name' do
    expect { run }.to output(/Soumission combinée écrite dans #{Regexp.escape(file)}/).to_stdout

    document = Nokogiri::XML(File.read(file))
    ids = document.xpath('//rim:RegistryObject[rim:Slot]/@id', namespaces).map(&:value)
    linked = document.xpath("//rim:RegistryObject[@xsi:type='rim:AssociationType']", namespaces)
      .flat_map { [it['sourceObject'], it['targetObject']] }

    expect(document.root.name).to eq('SubmitObjectsRequest')
    expect(ids.size).to eq(french_directories(answers).read.entries.size)
    expect(ids).to all(be_present)
    expect(linked.uniq).to match_array(ids)
  end

  context 'when the directories do not publish what the combined submission demands' do
    let(:answers) { french_answers(student_status_service: nil) }

    it 'writes the submission all the same, and names each lack' do
      expect { run }.to output(/R-LCM-SUB-S061/).to_stderr.and output(/Soumission combinée écrite/).to_stdout

      expect(File).to exist(file)
    end
  end

  context 'when a directory does not answer' do
    let(:answers) { french_answers.merge({ 'country-code' => 'FR' } => CommonServicesError.new('injoignable')) }

    it 'writes nothing and names the directory' do
      expect { run }.to raise_error(SystemExit).and output(/Evidence Broker : injoignable/).to_stderr

      expect(File).not_to exist(file)
    end
  end

  context 'when the deployment cannot reach the directories' do
    before do
      allow(Directories::FrenchDeclaration).to receive(:new).and_raise(ConfigurationError, 'trust store illisible')
    end

    it 'writes nothing and says the configuration is invalid' do
      expect { run }.to raise_error(SystemExit).and output(/trust store illisible/).to_stderr

      expect(File).not_to exist(file)
    end
  end

  context 'without a file' do
    let(:file) { nil }

    it 'says how to call it' do
      expect { run }.to raise_error(ArgumentError, /declaration:submission\[fichier\]/)
    end
  end
end
