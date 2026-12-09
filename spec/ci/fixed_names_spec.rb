require 'rails_helper'

# RG18: the names the same on every deployment — the owner and the database of
# the application, the database of the gateway and its account, the two
# accounts between the application and the gateway — are each written where
# the reader that needs them is, and these examples refuse two writings that
# differ. Without them, a rename in one file would pass every other check and
# fail on a server, at the first connection.
RSpec.describe 'the fixed names of the accounts and the databases' do
  def yaml(file) = YAML.load_file(Rails.root.join(file), aliases: true)

  def composition = yaml('docker-compose.yml')

  def shell_constant(file, name) = Rails.root.join(file).read[/^#{name}=(\S+)$/, 1]

  def database_configuration
    with_environment('CONNEXION_APPLICATIVE_BASE_DE_DONNEES' => nil) do
      YAML.safe_load(ERB.new(Rails.root.join('config/database.yml').read).result, aliases: true)
    end
  end

  describe 'of the application' do
    let(:image) { composition.dig('services', 'postgres', 'environment') }
    let(:workflow) { yaml('.github/workflows/tests.yml').dig('jobs', 'rspec', 'services', 'postgres', 'env') }

    it 'are those the image creates, and those the application connects with' do
      expect(image.values_at('POSTGRES_USER', 'POSTGRES_DB')).to eq(%w[oots_france oots_france])
      %w[development production].each do |environment|
        expect(database_configuration.fetch(environment).values_at('username', 'database'))
          .to eq(image.values_at('POSTGRES_USER', 'POSTGRES_DB'))
      end
    end

    # CA13: one line of `.env`, reaching the image that creates the owner and
    # every service of the application, under the name the application reads.
    it 'take the one password `.env` gives, on both sides' do
      line = '${MOT_DE_PASSE_BASE_DE_DONNEES:?à renseigner dans .env, cf. .env.template}'

      expect(image.fetch('POSTGRES_PASSWORD')).to eq(line)
      %w[web worker test].each do |service|
        expect(composition.dig('services', service, 'environment')).to include("MOT_DE_PASSE_BASE_DE_DONNEES=#{line}")
      end
    end

    it 'are those the server scripts name' do
      expect(shell_constant('scripts/postgres_versions.sh', 'BASE_APPLICATION')).to eq(image.fetch('POSTGRES_DB'))
    end

    it 'are those the image of tests.yml creates, the suite running on its own database' do
      expect(workflow.values_at('POSTGRES_USER', 'POSTGRES_DB')).to eq(image.values_at('POSTGRES_USER', 'POSTGRES_DB'))
      expect(database_configuration.dig('test', 'database')).to eq("#{image.fetch('POSTGRES_DB')}_test")
    end

    # CA16: the replay of the migrations runs on an empty database of its own,
    # under the owner the image created.
    it "leave the replay of the migrations a database that is not the suite's" do
      step = yaml('.github/workflows/tests.yml').dig('jobs', 'controles_rapides', 'steps')
        .find { it['name'] == 'Joue toutes les migrations sur une base vide' }
      address = URI(step.dig('env', 'DATABASE_URL'))

      expect([address.user, address.password]).to eq(workflow.values_at('POSTGRES_USER', 'POSTGRES_PASSWORD'))
      expect(address.path.delete_prefix('/')).not_to eq(database_configuration.dig('test', 'database'))
    end
  end

  # RG8: the requesters the demonstration asks under, as the template declares
  # them to a fresh installation.
  it 'declare the two entrances of the demonstration under the SIRET the code asks under' do
    template = Rails.root.join('.env.oots.template').read[/^DONNEES_REQUETEURS=(\{.*\}) #/, 1]

    expect(JSON.parse(template).keys).to eq(Demo::Entrance::ALL.map(&:requester_id))
  end

  describe 'of the gateway' do
    it 'are one name for the database and for the account it joins it under' do
      names = composition.fetch('x-domibus-database')

      expect(names.values_at('MYSQL_DATABASE', 'MYSQL_USER', 'DB_USER')).to eq(%w[domibus domibus domibus])
      %w[mysql domibus].each do |service|
        expect(composition.dig('services', service, 'environment')).to include(names)
      end
    end

    it 'are the accounts scripts/configure_domibus.sh lays, and those the application presents and expects' do
      expect(shell_constant('scripts/configure_domibus.sh', 'COMPTE_PLUGIN')).to eq(DomibusClient::LOGIN)
      expect(shell_constant('scripts/configure_domibus.sh', 'COMPTE_NOTIFICATION'))
        .to eq(DomibusNotificationsController::LOGIN)
    end
  end
end
