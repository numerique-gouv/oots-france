require 'rails_helper'

RSpec.describe 'scripts/upgrade_postgres.sh' do
  include ServerScriptSandbox

  def upgrade(**)
    run_script('upgrade_postgres.sh', FAUX_VERSION_CLUSTER: '18', FAUX_MAJEUR_CONTENEUR: '18', FAUX_EN_ROUTE: 'postgres', **)
  end

  def index_of(pattern)
    docker_calls.index { |call| call.match?(pattern) }
  end

  def switchover
    docker_calls.grep(/-c mv /)
  end

  it 'arrête l’application, exporte, charge, compare, puis bascule, dans cet ordre' do
    output, status = upgrade

    expect(status).to be_success, output
    steps = [/compose stop web worker fake-france-connect/, /pg_dump/, / -q -1 -d oots_france/, /query_to_xml/, /-c mv /]
    expect(steps.map { |step| index_of(step) }).to all(be_an(Integer)).and(eq(steps.map { |step| index_of(step) }.sort))
    expect(switchover).to contain_exactly(end_with("mv '/var/lib/postgresql/19/montee' '/var/lib/postgresql/19/docker'"),
      end_with("mv '/var/lib/postgresql/18/docker' '/var/lib/postgresql/18/avant-montee'"))
    expect(index_of(/compose up --detach --no-deps postgres\z/)).to be > index_of(/-c mv /)
    expect(index_of(/rails db:privileges/)).to be > index_of(/-c mv /)
  end

  it 'pose le cluster neuf hors du chemin que l’image surveille, et le démarre sur l’image de l’arbre' do
    upgrade

    expect(docker_calls).to include('compose run --detach --no-deps --name spec-postgres-montee -e PGDATA=/var/lib/postgresql/19/montee postgres')
  end

  it 'démarre l’ancien cluster sur son conteneur, sans le recréer sur l’image de l’arbre' do
    upgrade

    expect(index_of(/compose start postgres/)).to be < index_of(/pg_dump/)
    expect(docker_calls.take(index_of(/-c mv /)).grep(/compose (-f .* )?up .*postgres/)).to be_empty
  end

  it 'recrée l’ancien cluster sur l’image de sa version quand son conteneur a été retiré' do
    upgrade(FAUX_MAJEUR_CONTENEUR: '')

    override = docker_calls.find { |call| call.match?(/compose -f docker-compose.yml -f \S+ up --detach --no-deps postgres/) }
    expect(override).not_to be_nil
    expect(index_of(/compose start postgres/)).to be_nil
  end

  it 'retire, avant de poser le cluster neuf, le répertoire vide que l’image laisse à sa place' do
    upgrade

    cleanup = docker_calls.find { |call| call.include?("rm -rf '/var/lib/postgresql/19/montee'") }
    expect(cleanup).to include("[ -s '/var/lib/postgresql/19/docker/PG_VERSION' ] || rm -rf '/var/lib/postgresql/19/docker'")
    expect(docker_calls.index(cleanup)).to be < index_of(/--name spec-postgres-montee/)
  end

  it 'nomme la copie gardée et la commande qui la retire, sans redémarrer l’application' do
    output, = upgrade

    expect(output).to include('/var/lib/postgresql/18/avant-montee',
      'docker compose run --rm --no-deps --entrypoint rm postgres -rf /var/lib/postgresql/18/avant-montee')
    expect(docker_calls.grep(/up .*(web|worker)/)).to be_empty
  end

  it 'nomme la table qui diffère, et ne bascule pas' do
    output, status = upgrade(FAUX_LIGNES_AVANT: "public.audit_events 3\npublic.exchanges 2",
      FAUX_LIGNES_APRES: "public.audit_events 2\npublic.exchanges 2")

    expect(status.exitstatus).to eq(1)
    expect(output).to include('Les deux clusters diffèrent : public.audit_events', '« comparaison », avant la bascule')
    expect(output).not_to include('Les deux clusters diffèrent : public.audit_events public.exchanges')
    expect(switchover).to be_empty
    expect(docker_calls).to include('compose stop web worker fake-france-connect')
  end

  it 'compare les versions de schema_migrations, et monte une base qui n’en a pas encore' do
    _, status = upgrade(FAUX_MIGRATIONS: '20261101000000')
    expect(status).to be_success
    expect(docker_calls.grep(/SELECT version FROM schema_migrations/).size).to eq(2)

    File.delete(path('docker.log'))
    output, status = upgrade(FAUX_SANS_SCHEMA: '1')
    expect(status).to be_success, output
    expect(docker_calls.grep(/SELECT version FROM schema_migrations/)).to be_empty
  end

  it 'retire le cluster neuf et redémarre l’ancien quand le chargement échoue' do
    output, status = upgrade(FAUX_CHARGEMENT_ECHOUE: '1')

    expect(status.exitstatus).to eq(1)
    expect(output).to include('« chargement »', 'PostgreSQL 18 reste en service', 'relancer : make upgrade-postgres')
    failure = index_of(/ -q -1 -d /)
    expect(docker_calls.drop(failure)).to include('rm -f spec-postgres-montee', a_string_including("rm -rf '/var/lib/postgresql/19/montee'"),
      'compose start postgres')
    expect(switchover).to be_empty
  end

  it 'ne charge rien d’un export tronqué, et redémarre l’ancien cluster' do
    output, = upgrade(FAUX_DUMP_TRONQUE: '1', RELANCE: 'make update')

    expect(output).to include('« export »', 'relancer : make update')
    expect(index_of(/ -q -1 -d /)).to be_nil
    expect(switchover).to be_empty
    expect(docker_calls.drop(index_of(/pg_dump/))).to include('compose start postgres')
  end

  # The export holds the whole database, personal data included: a dropped SSH
  # session must not leave it behind.
  %w[HUP INT TERM].each do |signal|
    it "efface l’export quand un #{signal} interrompt la montée, et redémarre l’ancien cluster" do
      FileUtils.mkdir_p(path('tmp'))
      output, status = upgrade(FAUX_SIGNAL_PENDANT_EXPORT: signal, TMPDIR: path('tmp'))

      expect(status.exitstatus).to eq(1), output
      expect(Dir.children(path('tmp'))).to be_empty
      expect(output).to include('« export »', 'PostgreSQL 18 reste en service')
      expect(docker_calls.drop(index_of(/pg_dump/))).to include('compose start postgres')
      expect(index_of(/ -q -1 -d /)).to be_nil
    end
  end

  it 'mène la bascule à son terme quand un signal arrive entre ses deux déplacements' do
    output, status = upgrade(FAUX_SIGNAL_PENDANT_BASCULE: 'TERM')

    expect(status).to be_success, output
    expect(switchover.size).to eq(2)
    expect(output).to include('La base de l\'application est en PostgreSQL 19.')
  end

  it 'redémarre l’ancien cluster et le dit même quand un second signal arrive pendant le nettoyage' do
    output, status = upgrade(FAUX_SIGNAL_PENDANT_EXPORT: 'INT', FAUX_SIGNAL_PENDANT_NETTOYAGE: 'INT')

    expect(status.exitstatus).to eq(1), output
    expect(output).to include('relancer : make upgrade-postgres')
    expect(docker_calls.drop(index_of(/pg_dump/))).to include('compose start postgres')
  end

  it 'arrête sur un écart des versions de schema_migrations' do
    output, status = upgrade(FAUX_MIGRATIONS: '20261101000000 20261204000000', FAUX_MIGRATIONS_APRES: '20261101000000')

    expect(status.exitstatus).to eq(1)
    expect(output).to include('schema_migrations (versions)')
    expect(switchover).to be_empty
  end

  it 'ne prend pas un comptage en échec pour deux bases vides' do
    output, status = upgrade(FAUX_COMPTAGE_ECHOUE: '1')

    expect(status.exitstatus).to eq(1)
    expect(output).to include('« comparaison »')
    expect(switchover).to be_empty
  end

  it 'dit, sur un échec après la bascule, que la nouvelle version porte la base et qu’on corrige en avant' do
    output, status = upgrade(FAUX_PRIVILEGES_ECHOUE: '1')

    expect(status.exitstatus).to eq(2)
    expect(output).to include('après la bascule', 'PostgreSQL 19 porte la base', '/var/lib/postgresql/18/avant-montee', 'corrige en avant')
    expect(output).not_to include('relancer')
  end

  it 'dit comment écarter l’ancien cluster quand la bascule s’arrête entre ses deux déplacements' do
    output, status = upgrade(FAUX_ECART_ECHOUE: '1')

    expect(status.exitstatus).to eq(2)
    expect(output).to include('en pleine bascule', 'docker compose run --rm --no-deps --entrypoint mv postgres /var/lib/postgresql/18/docker /var/lib/postgresql/18/avant-montee')
    expect(output).not_to include('reste en service')
  end

  it 'refuse, sans rien arrêter, une composition qui ne nomme aucune image postgres' do
    output, status = upgrade(FAUX_VERSION_ARBRE: '')

    expect(status).not_to be_success
    expect(output).to include('aucune image postgres')
    expect(docker_calls.grep(/ stop /)).to be_empty
  end

  it 'repart d’un cluster neuf laissé par une tentative précédente' do
    upgrade

    expect(index_of(%r{rm -rf '/var/lib/postgresql/19/montee'})).to be < index_of(/--name spec-postgres-montee/)
  end

  it 'refuse, sans rien arrêter, quand la copie d’une montée précédente est encore là' do
    output, status = upgrade(FAUX_COPIE_EXISTE: '1')

    expect(status).not_to be_success
    expect(output).to include('/var/lib/postgresql/18/avant-montee existe déjà')
    expect(docker_calls.grep(/ stop /)).to be_empty
  end

  it 'n’a rien à monter quand la base est déjà de la version de l’arbre' do
    output, status = upgrade(FAUX_VERSION_CLUSTER: '19')

    expect(status).to be_success, output
    expect(output).to include('Rien à monter')
    expect(docker_calls.grep(/ stop |pg_dump/)).to be_empty
  end

  it 'refuse un arbre en retard sur la base' do
    output, status = upgrade(FAUX_VERSION_ARBRE: '18', FAUX_VERSION_CLUSTER: '19')

    expect(status).not_to be_success
    expect(output).to include('en retard sur la base')
    expect(docker_calls.grep(/ stop /)).to be_empty
  end
end
