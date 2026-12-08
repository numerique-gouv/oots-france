require 'rails_helper'

RSpec.describe 'scripts/rollback_server.sh' do
  include ServerScriptSandbox

  let(:departure) { git('rev-parse', 'HEAD') }

  def git(*)
    output, status = Open3.capture2e('git', '-c', 'user.name=spec', '-c', 'user.email=spec@example.org', *, chdir: checkout)
    raise output unless status.success?

    output.strip
  end

  before do
    write('.gitignore', "sauvegardes/\nbin/\ndocker.log\n.env*\ndomibus/\n")
    write('db/migrate/20261101000000_create_exchanges.rb', '')
    git('init', '-q', '-b', 'main')
    git('add', '.')
    git('commit', '-q', '-m', 'A')
    write('sauvegardes/.mise-a-jour', "ETAT=terminee\nCOMMIT=#{departure}\nSAUVEGARDE=2026-12-04T100000\n")
    FileUtils.mkdir_p(path('sauvegardes', '2026-12-04T100000'))
    write('db/migrate/20261204000000_add_column.rb', '')
    git('add', '.')
    git('commit', '-q', '-m', 'B')
  end

  it 'nomme la migration inconnue du commit de retour, la sauvegarde et la commande, sans rien toucher' do
    output, status = run_script('rollback_server.sh', FAUX_MIGRATIONS: '20261101000000 20261204000000')

    expect(status).not_to be_success
    expect(output).to include('20261204000000', 'make restore SAUVEGARDE=2026-12-04T100000 SEULEMENT=application ECRASER=application')
    expect(docker_calls.grep(/ stop |tag /)).to be_empty
    expect(git('rev-parse', 'HEAD')).not_to eq(departure)
  end

  it 'dit que la sauvegarde n’existe plus quand la rétention l’a emportée' do
    FileUtils.rm_rf(path('sauvegardes', '2026-12-04T100000'))

    output, status = run_script('rollback_server.sh', FAUX_MIGRATIONS: '20261101000000 20261204000000')

    expect(status).not_to be_success
    expect(output).to include("2026-12-04T100000, n'existe plus")
  end

  it 'refuse sans l’image que la mise à jour a gardée' do
    output, status = run_script('rollback_server.sh', FAUX_SANS_IMAGE: '1')

    expect(status).not_to be_success
    expect(output).to include('oots-france-app-spec:precedente')
  end

  it 'refuse un arbre qui porte des modifications suivies' do
    write('db/migrate/20261101000000_create_exchanges.rb', 'modifié')

    output, status = run_script('rollback_server.sh')

    expect(status).not_to be_success
    expect(output).to include('modifications suivies')
  end

  context 'when the schema is one the departure knows' do
    before do
      write('bin/make', "#!/bin/sh\nprintf 'make %s\\n' \"$*\" >> \"$FAUX_JOURNAL\"\n")
      FileUtils.chmod(0o755, path('bin', 'make'))
    end

    it 'ramène l’arbre et l’image d’avant, recompile, redémarre, et clôt la mise à jour' do
      output, status = run_script('rollback_server.sh', FAUX_MIGRATIONS: '20261101000000', FAUX_EN_ROUTE: 'web worker')

      expect(status).to be_success, output
      expect(git('rev-parse', 'HEAD')).to eq(departure)
      expect(docker_calls).to include('tag oots-france-app-spec:precedente oots-france-app-spec', 'make assets')
      expect(docker_calls.index('compose stop web worker')).to be < docker_calls.index('make assets')
      expect(File.read(path('sauvegardes/.mise-a-jour'))).to start_with('ETAT=revenue')
    end

    it 'ne se dit pas abouti quand un service ne tourne pas après le redémarrage' do
      output, status = run_script('rollback_server.sh', FAUX_MIGRATIONS: '20261101000000', FAUX_EN_ROUTE: 'web')

      expect(status).not_to be_success
      expect(output).to include('worker ne tourne pas', 'Retour inachevé')
      expect(File.read(path('sauvegardes/.mise-a-jour'))).to start_with('ETAT=terminee').and include("ARRIVEE=#{departure}")
    end
  end

  it 'refuse de traverser une montée de PostgreSQL, sans rien toucher' do
    write('docker-compose.yml', "services:\n  postgres:\n    image: postgres:18-alpine\n")
    git('add', '.')
    git('commit', '-q', '--amend', '--no-edit')
    head = git('rev-parse', 'HEAD')
    write('sauvegardes/.mise-a-jour', "ETAT=terminee\nCOMMIT=#{head}\nSAUVEGARDE=2026-12-04T100000\n")

    output, status = run_script('rollback_server.sh', FAUX_VERSION_CLUSTER: '19')

    expect(status).not_to be_success
    expect(output).to include('PostgreSQL 18', 'PostgreSQL 19', 'Corriger en avant')
    expect(docker_calls.grep(/ stop | up | start /)).to be_empty
  end

  it 'lit le schéma sur le cluster en service, sans recréer postgres sur l’image de l’arbre' do
    output, status = run_script('rollback_server.sh', FAUX_MIGRATIONS: '20261101000000 20261204000000',
      FAUX_VERSION_CLUSTER: '18', FAUX_EN_ROUTE: 'postgres', FAUX_MAJEUR_CONTENEUR: '18')

    expect(status).not_to be_success
    expect(output).to include('20261204000000')
    expect(docker_calls).to include('compose start postgres')
    expect(docker_calls.grep(/compose up .*postgres/)).to be_empty
  end

  it 'refuse sans mise à jour consignée' do
    FileUtils.rm(path('sauvegardes', '.mise-a-jour'))

    output, status = run_script('rollback_server.sh')

    expect(status).not_to be_success
    expect(output).to include('Aucune mise à jour consignée')
  end
end
