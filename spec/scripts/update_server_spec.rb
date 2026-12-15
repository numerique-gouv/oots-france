require 'rails_helper'

# The copy that pulled is played directly — MISE_A_JOUR_TIREE set —, from a
# throwaway repository whose commits stand for the versions deployed. The
# environment checks and `make` are stubbed; what is under test is the version
# the update records for the rollback.
RSpec.describe 'scripts/update_server.sh' do
  include ServerScriptSandbox

  def git(*)
    output, status = Open3.capture2e('git', '-c', 'user.name=spec', '-c', 'user.email=spec@example.org', *, chdir: checkout)
    raise output unless status.success?

    output.strip
  end

  def commit(message)
    write("versions/#{message}", message)
    git('add', '.')
    git('commit', '-q', '-m', message)
    git('rev-parse', 'HEAD')
  end

  def update(departure: nil, **fakes)
    variables = { MISE_A_JOUR_TIREE: '1', MISE_A_JOUR_DEPART: departure, FAUX_EN_ROUTE: 'web worker' }.compact
    run_script('update_server.sh', **variables, **fakes)
  end

  def state
    File.read(path('sauvegardes/.mise-a-jour')).lines(chomp: true).to_h { |line| line.split('=', 2) }
  end

  before do
    %w[check_environment.sh check_secrets.sh].each do |check|
      write("scripts/#{check}", "#!/bin/sh\n")
      FileUtils.chmod(0o755, path('scripts', check))
    end
    write('bin/make', "#!/bin/sh\n")
    FileUtils.chmod(0o755, path('bin', 'make'))
    write('.gitignore', "sauvegardes/\nbin/\ndocker.log\n.env*\ndomibus/\n")
    git('init', '-q', '-b', 'main')
  end

  it 'consigne la version d’où le tirage part, et garde son image' do
    a = commit('A')
    b = commit('B')

    output, status = update(departure: a)

    expect(status).to be_success, output
    expect(state).to include('ETAT' => 'terminee', 'COMMIT' => a, 'ARRIVEE' => b)
    expect(docker_calls).to include('tag oots-france-app-spec oots-france-app-spec:precedente')
  end

  # A variable docker-compose.yml interpolates under `:?`, missing from `.env`,
  # empties the name of the image to keep: the run stops on the check that
  # names it, before recording a departure the rollback could not lead to.
  it 'ne consigne aucun départ quand les fichiers d’environnement sont incomplets' do
    write('scripts/check_environment.sh', "#!/bin/sh\necho 'DATABASE_PASSWORD manque' >&2\nexit 1\n")
    a = commit('A')
    commit('B')

    output, status = update(departure: a)

    expect(status).not_to be_success
    expect(output).to include('DATABASE_PASSWORD manque')
    expect(File).not_to exist(path('sauvegardes/.mise-a-jour'))
    expect(docker_calls.grep(/tag|config --images/)).to be_empty
  end

  it 's’arrête avant d’arrêter les services quand .env.oots porte encore URL_OOTS_FRANCE, en nommant OOTS_FRANCE_URL' do
    FileUtils.cp(File.join(ServerScriptSandbox::REPOSITORY, 'scripts/check_environment.sh'), path('scripts'))
    write('.env.oots.template', "OOTS_FRANCE_URL=http://localhost:3000\n")
    write('.env.oots', "URL_OOTS_FRANCE=http://localhost:3000\n")
    a = commit('A')
    commit('B')

    output, status = update(departure: a)

    expect(status).not_to be_success
    expect(output).to include('OOTS_FRANCE_URL')
    expect(docker_calls.grep(/ stop |compose build|compose up/)).to be_empty
    expect(File).not_to exist(path('sauvegardes/.mise-a-jour'))
  end

  it 'construit pour un serveur l’image sans navigateur ni compilateur' do
    write('.env.oots', "RAILS_ENV=production\n")
    commit('A')

    output, status = update

    expect(status).to be_success, output
    expect(docker_calls.each_cons(2)).to include(['compose build web', 'IMAGE_TARGET=production'])
  end

  it 'construit ailleurs l’image d’un poste' do
    commit('A')

    output, status = update

    expect(status).to be_success, output
    expect(docker_calls.each_cons(2)).to include(['compose build web', 'IMAGE_TARGET='])
  end

  it 'ne se dit pas terminée quand worker ne tourne pas après le redémarrage' do
    a = commit('A')
    commit('B')

    output, status = update(departure: a, FAUX_EN_ROUTE: 'web')

    expect(status).not_to be_success
    expect(output).to include('worker ne tourne pas')
    expect(state).not_to include('ETAT' => 'terminee')
  end

  it 'ne consigne rien quand rien n’a changé depuis la dernière mise à jour' do
    a = commit('A')
    b = commit('B')
    write('sauvegardes/.mise-a-jour', "ETAT=terminee\nCOMMIT=#{a}\nSAUVEGARDE=\nARRIVEE=#{b}\n")

    update(departure: b)

    expect(state).to include('COMMIT' => a, 'ARRIVEE' => b)
    expect(docker_calls.grep(/^tag /)).to be_empty
  end

  it 'consigne la version que la dernière mise à jour a laissée, quand l’arbre a été tiré à la main depuis' do
    a = commit('A')
    b = commit('B')
    c = commit('C')
    write('sauvegardes/.mise-a-jour', "ETAT=terminee\nCOMMIT=#{a}\nSAUVEGARDE=\nARRIVEE=#{b}\n")

    update(departure: c)

    expect(state).to include('COMMIT' => b, 'ARRIVEE' => c)
  end

  context 'with a pending migration' do
    let!(:departure) { commit('A') }

    before { commit('B') }

    def migrate(**)
      update(departure:, FAUX_EN_ATTENTE: '20261204000000', **)
    end

    def index_of(pattern)
      docker_calls.index { |call| call.match?(pattern) }
    end

    it 'arrête l’application et sauvegarde avant de migrer, puis consigne la sauvegarde' do
      output, status = migrate

      expect(status).to be_success, output
      expect(index_of(/compose stop web worker/)).to be < index_of(/pg_dump/)
      expect(index_of(/pg_dump/)).to be < index_of(/db:prepare/)
      expect(state).to include('ETAT' => 'terminee', 'COMMIT' => departure, 'SAUVEGARDE' => Dir.children(path('sauvegardes')).grep(/\A\d/).first)
    end

    it 'ne migre rien quand la sauvegarde échoue' do
      output, status = migrate(FAUX_DUMP_TRONQUE: '1')

      expect(status).not_to be_success
      expect(output).to include('La sauvegarde a échoué', 'make rollback')
      expect(index_of(/db:prepare/)).to be_nil
    end

    it 'ne touche à rien quand l’état des migrations est illisible' do
      write('bin/docker', "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \"$FAUX_JOURNAL\"\ncase \"$*\" in *db:migrate:status*) exit 1 ;; *'config --images'*) echo postgres:19-alpine ;; *'for f in'*PG_VERSION*) echo 19 ;; esac\n")

      output, status = migrate

      expect(status).not_to be_success
      expect(output).to include('illisible')
      expect(docker_calls.grep(/stop|db:prepare/)).to be_empty
    end

    it 'laisse l’application arrêtée quand une migration échoue, et nomme la sauvegarde d’avant la première' do
      write('sauvegardes/2026-12-01T000000/application.sql', '')
      write('sauvegardes/.mise-a-jour', "ETAT=en_cours\nCOMMIT=#{departure}\nSAUVEGARDE=2026-12-01T000000\nARRIVEE=\n")

      output, status = migrate(FAUX_PREPARE_ECHOUE: '1')

      expect(status).not_to be_success
      expect(output).to include('Échouée : 20261204000000', 'make restore BACKUP=2026-12-01T000000', 'make rollback')
      expect(state).to include('SAUVEGARDE' => '2026-12-01T000000')
      expect(docker_calls.grep(/compose up .*web/)).to be_empty
    end

    it 'nomme la nouvelle sauvegarde quand celle d’avant la première migration n’existe plus' do
      write('sauvegardes/.mise-a-jour', "ETAT=en_cours\nCOMMIT=#{departure}\nSAUVEGARDE=2026-12-01T000000\nARRIVEE=\n")

      output, = migrate(FAUX_PREPARE_ECHOUE: '1')

      taken = Dir.children(path('sauvegardes')).grep(/\A\d/).first
      expect(state).to include('SAUVEGARDE' => taken)
      expect(output).to include("make restore BACKUP=#{taken}")
    end
  end

  context 'when the tree names a more recent PostgreSQL than the cluster' do
    let!(:departure) { commit_naming('A', 18) }

    before { commit_naming('B', 19) }

    def commit_naming(message, version)
      write('docker-compose.yml', "services:\n  postgres:\n    image: postgres:#{version}-alpine\n")
      commit(message)
    end

    def upgrade(**)
      update(departure:, FAUX_VERSION_CLUSTER: '18', FAUX_MAJEUR_CONTENEUR: '18', **)
    end

    def index_of(pattern)
      docker_calls.index { |call| call.match?(pattern) }
    end

    it 'sauvegarde le cluster en service, services arrêtés, monte après la construction, puis migre' do
      output, status = upgrade(FAUX_EN_ATTENTE: '20261204000000')

      expect(status).to be_success, output
      steps = [/compose build web/, /compose stop web worker/, /pg_dump --no-owner --no-privileges -U/, /-c mv /, /db:prepare/]
      expect(steps.map { |step| index_of(step) }).to all(be_an(Integer)).and(eq(steps.map { |step| index_of(step) }.sort))
      expect(docker_calls.grep(/pg_dump --no-owner --no-privileges -U/).size).to eq(1)
      expect(docker_calls.take(index_of(/-c mv /)).grep(/compose up .*postgres/)).to be_empty
      expect(state).to include('ETAT' => 'terminee', 'SAUVEGARDE' => Dir.children(path('sauvegardes')).grep(/\A\d/).first)
    end

    it 'ne dit pas en finissant que make rollback ramène la version d’avant' do
      output, status = upgrade

      expect(status).to be_success, output
      expect(output).to include('changé de version majeure', 'make rollback refusera')
      expect(output).not_to include('make rollback ramène')
    end

    it 'garde consignée la sauvegarde de la première tentative, et nomme la relance et make rollback quand la montée échoue' do
      write('sauvegardes/2026-12-01T000000/application.sql', '')
      write('sauvegardes/.mise-a-jour', "ETAT=en_cours\nCOMMIT=#{departure}\nSAUVEGARDE=2026-12-01T000000\nARRIVEE=\n")

      output, status = upgrade(FAUX_CHARGEMENT_ECHOUE: '1')

      expect(status).not_to be_success
      expect(output).to include('« chargement »', 'relancer : make update', 'make rollback')
      expect(state).to include('SAUVEGARDE' => '2026-12-01T000000')
      expect(index_of(/db:prepare/)).to be_nil
    end

    it 'ne monte rien quand la sauvegarde d’avant la montée échoue, et nomme make rollback' do
      output, status = upgrade(FAUX_DUMP_TRONQUE: '1')

      expect(status).not_to be_success
      expect(output).to include('La sauvegarde a échoué', 'make rollback')
      expect(index_of(/PGDATA=/)).to be_nil
    end

    it 'ne propose pas make rollback quand la montée échoue après la bascule' do
      output, status = upgrade(FAUX_PRIVILEGES_ECHOUE: '1')

      expect(status).not_to be_success
      expect(output).to include('après la bascule')
      expect(output).not_to include('     make rollback')
    end

    it 'dit, quand l’état des migrations est illisible après la montée, que la base a changé et comment la remettre' do
      output, status = upgrade(FAUX_STATUT_ILLISIBLE: '1')

      expect(status).not_to be_success
      expect(output).to include('après la montée', 'PostgreSQL 19', 'make restore BACKUP=')
      expect(output).not_to include('rien n\'a été arrêté')
    end

    it 'refuse un volume qui porte deux clusters, sans rien arrêter ni construire' do
      output, status = upgrade(FAUX_VERSION_CLUSTER: '18 19')

      expect(status).not_to be_success
      expect(output).to include('18 19')
      expect(docker_calls.grep(/ stop |compose build/)).to be_empty
    end

    it 'ne nomme pas make rollback quand une migration échoue après la bascule' do
      write('sauvegardes/2026-12-01T000000/application.sql', '')
      write('sauvegardes/.mise-a-jour', "ETAT=en_cours\nCOMMIT=#{departure}\nSAUVEGARDE=2026-12-01T000000\nARRIVEE=\n")

      output, status = update(departure:, FAUX_VERSION_CLUSTER: '19', FAUX_EN_ATTENTE: '20261204000000', FAUX_PREPARE_ECHOUE: '1')

      expect(status).not_to be_success
      expect(output).to include('make restore BACKUP=2026-12-01T000000', 'Corriger en avant')
      expect(output).not_to include('     make rollback')
      expect(index_of(/-c mv /)).to be_nil
    end
  end

  it 'refuse un volume illisible, sans rien arrêter ni construire' do
    a = commit('A')
    commit('B')

    output, status = update(departure: a, FAUX_VOLUME_ILLISIBLE: '1')

    expect(status).not_to be_success
    expect(output).to include('illisible')
    expect(docker_calls.grep(/ stop | up |compose build/)).to be_empty
  end

  it 'refuse un arbre qui nomme un PostgreSQL plus ancien que le cluster, sans rien arrêter ni recréer' do
    a = commit('A')
    commit('B')

    output, status = update(departure: a, FAUX_VERSION_ARBRE: '18', FAUX_VERSION_CLUSTER: '19')

    expect(status).not_to be_success
    expect(output).to include('PostgreSQL 18', 'PostgreSQL 19', 'make rollback')
    expect(docker_calls.grep(/ stop | up |compose build/)).to be_empty
    expect(state).to include('COMMIT' => a)
  end

  it 'ne réécrit pas la version consignée quand une mise à jour arrêtée en chemin est rejouée' do
    a = commit('A')
    b = commit('B')
    write('sauvegardes/.mise-a-jour', "ETAT=en_cours\nCOMMIT=#{a}\nSAUVEGARDE=\nARRIVEE=\n")

    update(departure: b)

    expect(state).to include('COMMIT' => a, 'ARRIVEE' => b)
    expect(docker_calls.grep(/^tag /)).to be_empty
  end
end
