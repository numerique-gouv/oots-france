require 'rails_helper'
require 'open3'

# The script is exercised as it ships, in a directory of its own holding the
# templates of the repository, the files a deployment would have written from
# them — every secret replaced, but what an example sets — and the model the
# secret of the fake FranceConnect+ is read from.
RSpec.describe 'scripts/check_secrets.sh' do
  let(:root) { Pathname(File.expand_path('../..', __dir__)) }
  let(:secrets) do
    root.join('scripts/secret_variables').readlines.filter_map { |line| line[/\A([A-Z_0-9]+)\s/, 1] }
  end
  let(:public_token) { template_value('API_PARTICULIER_TOKEN') }

  def template_value(name)
    root.glob('.env*.template').each do |template|
      line = template.readlines.find { |read| read.start_with?("#{name}=") }
      return line.delete_prefix("#{name}=").split(' #').first.strip if line
    end
  end

  def verdict_with(overrides)
    Dir.mktmpdir do |directory|
      directory = Pathname(directory)
      copy(%w[scripts/check_secrets.sh scripts/secret_variables app/models/france_connect_instance.rb], directory)
      root.glob('.env*.template').each { |template| install(template, directory, overrides) }

      Open3.capture2e('sh', directory.join('scripts/check_secrets.sh').to_s)
    end
  end

  def copy(paths, directory)
    paths.each do |path|
      directory.join(path).dirname.mkpath
      FileUtils.cp(root.join(path), directory.join(path))
    end
  end

  def install(template, directory, overrides)
    FileUtils.cp(template, directory)
    installed = template.readlines.filter_map { |line| installed_line(line, overrides) }
    directory.join(template.basename.to_s.delete_suffix('.template')).write(installed.join)
  end

  def installed_line(line, overrides)
    name = line[/\A([A-Z_0-9]+)=/, 1] or return
    value = overrides.fetch(name) { "deploiement-#{name.downcase}" if secrets.include?(name) }
    "#{name}=#{value || line.delete_prefix("#{name}=").split(' #').first.strip}\n"
  end

  # CA21.
  it 'admet le jeton public du staging à côté de l’adresse du staging' do
    output, status = verdict_with('API_PARTICULIER_TOKEN' => public_token)

    expect(status).to be_success, output
  end

  it 'refuse le jeton public à côté de toute autre adresse' do
    output, status = verdict_with('API_PARTICULIER_TOKEN' => public_token,
      'API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr')

    expect(status).not_to be_success
    expect(output).to include('API_PARTICULIER_TOKEN porte encore la valeur de développement')
  end

  # CA9.
  it 'admet le jeton public à côté du staging écrit avec une barre finale' do
    output, status = verdict_with('API_PARTICULIER_TOKEN' => public_token,
      'API_PARTICULIER_URL' => "#{template_value('API_PARTICULIER_URL')}/")

    expect(status).to be_success, output
  end

  describe 'le faux FranceConnect+ sur un déploiement de production' do
    # CA5.
    it 'le refuse sur les annuaires de production' do
      output, status = verdict_with('API_PARTICULIER_TOKEN' => public_token, 'COMMON_SERVICES_ENVIRONMENT' => 'prod')

      expect(status).not_to be_success
      expect(output).to include('le faux FranceConnect+ est déclaré sur un déploiement de production',
        'COMMON_SERVICES_ENVIRONMENT=prod', 'vider FAKE_FRANCE_CONNECT_ISSUER.')
    end

    it 'le refuse à côté d’une autre API Particulier' do
      output, status = verdict_with('API_PARTICULIER_TOKEN' => 'jeton-datapass',
        'API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr')

      expect(status).not_to be_success
      expect(output).to include('le faux FranceConnect+ est déclaré', 'API_PARTICULIER_URL hors du staging')
    end

    it 'lit les annuaires de production quelle que soit leur casse' do
      output, status = verdict_with('API_PARTICULIER_TOKEN' => public_token, 'COMMON_SERVICES_ENVIRONMENT' => 'PROD')

      expect(status).not_to be_success
      expect(output).to include('COMMON_SERVICES_ENVIRONMENT=prod')
    end

    it 'nomme les deux marqueurs à la fois' do
      output, status = verdict_with('API_PARTICULIER_TOKEN' => 'jeton-datapass', 'COMMON_SERVICES_ENVIRONMENT' => 'prod',
        'API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr')

      expect(status).not_to be_success
      expect(output).to include('COMMON_SERVICES_ENVIRONMENT=prod, API_PARTICULIER_URL hors du staging')
    end

    # RG7: the secret of the fake is read in the code, and an example that
    # finds it proves the reading — an empty one would never be refused.
    it 'refuse le vrai déclaré avec le secret du faux' do
      output, status = verdict_with({ 'API_PARTICULIER_TOKEN' => public_token }
        .merge(only_the_real_france_connect, 'REAL_FRANCE_CONNECT_CLIENT_SECRET' => FranceConnectInstance::FAKE_CLIENT_SECRET))

      expect(status).not_to be_success
      expect(output).to include('REAL_FRANCE_CONNECT_CLIENT_SECRET porte le secret que app/models/france_connect_instance.rb publie')
    end

    it 'admet la production qui ne déclare que le vrai' do
      output, status = verdict_with({ 'API_PARTICULIER_TOKEN' => 'jeton-datapass',
                                      'COMMON_SERVICES_ENVIRONMENT' => 'prod',
                                      'API_PARTICULIER_URL' => 'https://particulier.api.gouv.fr' }
        .merge(only_the_real_france_connect))

      expect(status).to be_success, output
    end
  end

  # CA14: the password of the owner of the database is written once, and so
  # named once.
  it 'refuse toujours une autre valeur de développement, le mot de passe de la base sous son seul nom' do
    output, status = verdict_with('API_PARTICULIER_TOKEN' => public_token,
      'DATABASE_PASSWORD' => template_value('DATABASE_PASSWORD'))

    expect(status).not_to be_success
    expect(output).to include('.env : DATABASE_PASSWORD porte encore la valeur de développement')
    expect(output.scan('porte encore la valeur de développement').size).to eq(1)
  end
end
