require 'rails_helper'
require 'open3'

# The script is run as it ships, in a directory of its own holding the scripts
# and templates of the repository, under an environment holding only what an
# operator would pass: the suite's own variables would otherwise read as
# secrets passed on the command line.
RSpec.describe 'scripts/setup_server.sh' do
  let(:root) { Pathname(File.expand_path('../..', __dir__)) }

  def run_with(environment)
    Dir.mktmpdir do |directory|
      FileUtils.cp_r(root.join('scripts'), directory)
      root.glob('.env*.template').each { |template| FileUtils.cp(template, directory) }
      output, status = Open3.capture2e({ 'PATH' => ENV.fetch('PATH'), 'OOTS_FRANCE_URL' => 'https://x.example' }
        .merge(environment), 'sh', 'scripts/setup_server.sh', chdir: directory, unsetenv_others: true)

      yield output, status, Pathname(directory)
    end
  end

  def template_token = root.join('.env.oots.template').read[/^API_PARTICULIER_TOKEN=(\S+)/, 1]

  # RG23.
  it 'keeps the public token of the staging where the deployment joins the staging' do
    run_with({}) do |output, status, directory|
      expect(status).to be_success, output
      expect(directory.join('.env.oots').read).to include("API_PARTICULIER_TOKEN=#{template_token}")
    end
  end

  # CA14: the password of the owner of the database, on its one line of `.env`.
  it 'engenders the password of the database on its one line' do
    run_with({}) do |output, status, directory|
      expect(status).to be_success, output
      lines = directory.glob('.env*').reject { |file| file.extname == '.template' }
        .flat_map { |file| file.readlines.grep(/\ADATABASE_PASSWORD=/).map { [file.basename.to_s, it] } }
      expect(lines.map(&:first)).to eq(['.env'])
      expect(lines.first.last).to match(/\ADATABASE_PASSWORD=\h{32}\n\z/)
    end
  end

  it 'demands the token where the deployment joins another address' do
    run_with('API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr') do |output, status|
      expect(status).not_to be_success
      expect(output).to include('API_PARTICULIER_TOKEN est délivré par un tiers')
    end
  end

  # CA9: the staging written with a final slash is still the staging.
  it 'keeps the public token and the fake beside the staging written with a final slash' do
    staging = root.join('.env.oots.template').read[/^API_PARTICULIER_URL=(\S+)/, 1]

    run_with('API_PARTICULIER_URL' => "#{staging}/") do |output, status, directory|
      expect(status).to be_success, output
      expect(directory.join('.env.oots').read).to include("API_PARTICULIER_TOKEN=#{template_token}")
    end
  end

  describe 'a deployment of production' do
    let(:fake) { Settings::FRANCE_CONNECT.fetch('fake').values }
    let(:real_api) { { 'API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr', 'API_PARTICULIER_TOKEN' => 'jeton-datapass' } }

    def written(directory) = directory.glob('.env*').reject { |file| file.extname == '.template' }

    # CA8.
    it 'refuses the fake beside another API Particulier, writing nothing' do
      run_with(real_api) do |output, status, directory|
        expect(status).not_to be_success
        expect(output).to include('Déploiement de production', *fake)
        expect(output).to include('Passer vides à ce script : FAKE_FRANCE_CONNECT_ISSUER, et déclarer')
        expect(written(directory)).to be_empty
      end
    end

    it 'refuses the fake on the directories of production' do
      run_with('COMMON_SERVICES_ENVIRONMENT' => 'prod') do |output, status, directory|
        expect(status).not_to be_success
        expect(output).to include('Déploiement de production', *fake)
        expect(written(directory)).to be_empty
      end
    end

    it 'reads the directories of production whatever their case' do
      run_with('COMMON_SERVICES_ENVIRONMENT' => 'PROD') do |output, status|
        expect(status).not_to be_success
        expect(output).to include('Déploiement de production')
      end
    end

    it 'refuses a variable of the fake passed with a value' do
      run_with(real_api.merge(only_the_real_france_connect, 'FAKE_FRANCE_CONNECT_ISSUER' => 'http://x.example')) do |output, status, directory|
        expect(status).not_to be_success
        expect(output).to include(' FAKE_FRANCE_CONNECT_ISSUER')
        expect(written(directory)).to be_empty
      end
    end

    it 'installs it with the fake passed empty, and the token passed' do
      run_with(real_api.merge(only_the_real_france_connect)) do |output, status, directory|
        expect(status).to be_success, output
        expect(directory.join('.env.oots').read).to include('API_PARTICULIER_TOKEN=jeton-datapass', "FAKE_FRANCE_CONNECT_ISSUER=\n")
      end
    end
  end
end
