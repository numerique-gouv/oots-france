require 'rails_helper'

RSpec.describe 'scripts/backup_server.sh' do
  include ServerScriptSandbox

  def backups
    Dir.children(path('sauvegardes')).reject { |name| name.start_with?('.') }.sort
  end

  def archived(name, file)
    Open3.capture2('tar', 'tzf', path('sauvegardes', name, file)).first.split("\n")
  end

  it 'écrit les deux bases et ./domibus, fichiers cachés compris, dans un répertoire daté, sans aucun .env' do
    output, status = run_script('backup_server.sh')

    expect(status).to be_success, output
    expect(backups).to contain_exactly(match(/\A\d{4}-\d\d-\d\dT\d{6}\z/))
    expect(Dir.children(path('sauvegardes', backups.first))).to contain_exactly('application.sql', 'passerelle.sql', 'domibus.tgz')
    expect(archived(backups.first, 'domibus.tgz')).to include('./.configured', './keystores/gateway_keystore.p12')
    expect(docker_calls.grep(/pg_dump/)).to contain_exactly(end_with(' oots_france'))
  end

  it 'ne laisse lire la sauvegarde qu’à l’équipe OOTS-France, elle porte des clés privées' do
    run_script('backup_server.sh', '2026-12-04T120000')

    entries = [path('sauvegardes', '2026-12-04T120000')] + Dir[path('sauvegardes', '2026-12-04T120000', '*')]
    expect(entries.map { |entry| File.stat(entry).mode & 0o077 }).to all(eq(0))
  end

  it 'emporte ./nginx et le docker-compose.override.yml quand ils existent' do
    write('nginx/conf/nginx.conf', 'server {}')
    write('docker-compose.override.yml', 'services: {}')

    output, status = run_script('backup_server.sh', '2026-12-04T120000')

    expect(status).to be_success, output
    expect(Dir.children(path('sauvegardes', '2026-12-04T120000'))).to include('nginx.tgz', 'docker-compose.override.yml')
    expect(archived('2026-12-04T120000', 'nginx.tgz')).to include('./conf/nginx.conf')
  end

  it 'refuse un cluster d’une autre version que l’arbre, sans rien écrire ni retirer' do
    write('sauvegardes/2026-12-01T000000/application.sql', '')

    output, status = run_script('backup_server.sh', FAKE_CLUSTER_VERSION: '18')

    expect(status).not_to be_success
    expect(output).to include('make upgrade-postgres')
    expect(backups).to eq(['2026-12-01T000000'])
    expect(docker_calls.grep(/up .*postgres|pg_dump/)).to be_empty
  end

  it 'sauvegarde le cluster en service sur sa version quand la mise à jour le demande' do
    output, status = run_script('backup_server.sh', FAKE_CLUSTER_VERSION: '18', FAKE_RUNNING: 'postgres',
      FAKE_CONTAINER_MAJOR: '18', POSTGRES_RUNNING: '1')

    expect(status).to be_success, output
    expect(docker_calls).to include('compose start postgres')
    expect(docker_calls.grep(/up .*postgres/)).to be_empty
  end

  it 'sort en erreur sur un export tronqué, et ne laisse aucun répertoire' do
    output, status = run_script('backup_server.sh', FAKE_DUMP_TRUNCATED: '1')

    expect(status).not_to be_success
    expect(output).to include("l'export de la base de l'application est tronqué")
    expect(backups).to be_empty
  end

  it 'refuse un nom qui n’est pas une date, que la rétention ne saurait classer' do
    output, status = run_script('backup_server.sh', 'avant-essai')

    expect(status).not_to be_success
    expect(output).to include('n\'est pas une date')
    expect(docker_calls).to be_empty
  end

  it 'sort en erreur sur un export tronqué de la passerelle, et ne laisse aucun répertoire' do
    output, status = run_script('backup_server.sh', FAKE_GATEWAY_DUMP_TRUNCATED: '1')

    expect(status).not_to be_success
    expect(output).to include("l'export de la base de la passerelle est tronqué")
    expect(backups).to be_empty
  end

  context 'with seven backups already on the machine' do
    before { 1.upto(7) { |day| FileUtils.mkdir_p(path('sauvegardes', "2026-11-0#{day}T000000")) } }

    it 'retire la plus ancienne quand la huitième se termine' do
      output, status = run_script('backup_server.sh')

      expect(status).to be_success, output
      expect(backups.size).to eq(7)
      expect(backups).not_to include('2026-11-01T000000')
    end

    it 'garde la plus ancienne quand la dernière mise à jour l’a prise' do
      write('sauvegardes/.mise-a-jour', "ETAT=terminee\nCOMMIT=abc\nSAUVEGARDE=2026-11-01T000000\n")

      run_script('backup_server.sh')

      expect(backups.size).to eq(8)
      expect(backups).to include('2026-11-01T000000')
    end

    it 'n’en retire aucune quand la huitième échoue' do
      run_script('backup_server.sh', FAKE_DUMP_TRUNCATED: '1')

      expect(backups.size).to eq(7)
    end

    # CA11: seven, whatever a leftover line of `.env` says, and the one
    # the last update took on top of them.
    it 'en garde sept et celle de la dernière mise à jour, quoi que .env porte encore' do
      FileUtils.mkdir_p(path('sauvegardes', '2026-10-31T000000'))
      write('sauvegardes/.mise-a-jour', "ETAT=terminee\nCOMMIT=abc\nSAUVEGARDE=2026-10-31T000000\n")
      write('.env', "MYSQL_ROOT_PASSWORD=root_ci\nSAUVEGARDES_GARDEES=1\n")

      output, status = run_script('backup_server.sh', '2026-12-04T120000')

      expect(status).to be_success, output
      expect(backups).to eq(%w[2026-10-31T000000 2026-11-02T000000 2026-11-03T000000 2026-11-04T000000
                               2026-11-05T000000 2026-11-06T000000 2026-11-07T000000 2026-12-04T120000])
    end

    it 'ne touche pas à ce qui n’est pas une sauvegarde datée' do
      FileUtils.mkdir_p([path('sauvegardes', 'copie-manuelle'), path('sauvegardes', '2026-10-01T000000.en-cours')])

      run_script('backup_server.sh')

      expect(Dir.children(path('sauvegardes'))).to include('copie-manuelle', '2026-10-01T000000.en-cours')
    end
  end
end
