require 'rails_helper'

RSpec.describe 'scripts/restore_server.sh' do
  include ServerScriptSandbox

  let(:backup) { 'sauvegardes/2026-12-01T000000' }

  before do
    write("#{backup}/application.sql", "CREATE TABLE a ();\n-- PostgreSQL database dump complete\n--\n\n\\unrestrict cle\n")
    write("#{backup}/passerelle.sql", "-- Dump completed on 2026-12-01\n")
    archive("#{backup}/domibus.tgz", '.configured' => '', 'keystores/gateway_keystore.p12' => 'clé sauvegardée')
  end

  def archive(relative, files)
    Dir.mktmpdir do |source|
      files.each do |name, content|
        FileUtils.mkdir_p(File.dirname(File.join(source, name)))
        File.write(File.join(source, name), content)
      end
      system('tar', 'czf', path(relative), '-C', source, '.', exception: true)
    end
  end

  def touching_calls
    docker_calls.grep(/ stop | run | -q -1 /).grep_v(/PG_VERSION/)
  end

  it 'refuse d’écraser une base de l’application qui porte une table, sans y toucher' do
    output, status = run_script('restore_server.sh', '2026-12-01T000000',
      SEULEMENT: 'application', FAUX_BASE_EXISTE: '1', FAUX_TABLES: '12')

    expect(status).not_to be_success
    expect(output).to include('porte 12 tables', 'ECRASER=application')
    expect(touching_calls).to be_empty
  end

  it 'refuse la restauration entière sans la demande expresse pour la passerelle, sans rien arrêter' do
    output, status = run_script('restore_server.sh', '2026-12-01T000000', ECRASER: 'application')

    expect(status).not_to be_success
    expect(output).to include('ECRASER="application passerelle"')
    expect(docker_calls).to be_empty
  end

  it 'restaure la base de l’application seule quand on le demande, et ne redémarre que ce qui tournait' do
    write('domibus/ancien', 'à garder')

    output, status = run_script('restore_server.sh', '2026-12-01T000000',
      SEULEMENT: 'application', ECRASER: 'application passerelle', FAUX_BASE_EXISTE: '1', FAUX_TABLES: '12')

    expect(status).to be_success, output
    stop = docker_calls.index('compose stop web worker fake-france-connect')
    load = docker_calls.index { |call| call.end_with?(' -q -1 -d oots_france') }
    privileges = docker_calls.index('compose run --rm --no-deps web bundle exec rails db:privileges')
    expect([stop, load, privileges]).to all(be_an(Integer))
    expect(stop).to be < load
    expect(load).to be < privileges
    expect(docker_calls.grep(/compose up --detach --no-deps (web|domibus)/)).to be_empty
    expect(output).to include("L'application n'était pas en route")
    expect(docker_calls.grep(/mysql|stop -t 90 domibus/)).to be_empty
    expect(File.read(path('domibus/ancien'))).to eq('à garder')
  end

  it 'laisse l’application arrêtée quand la sauvegarde précède la version de l’arbre' do
    output, status = run_script('restore_server.sh', '2026-12-01T000000',
      SEULEMENT: 'application', ECRASER: 'application', FAUX_EN_ROUTE: 'web worker', FAUX_EN_ATTENTE: '20261204000000')

    expect(status).to be_success, output
    expect(output).to include('20261204000000', 'make rollback')
    expect(docker_calls.grep(/compose up --detach --no-deps web/)).to be_empty
  end

  it 'refuse un cluster d’une autre version que l’arbre en nommant la montée, sans rien toucher' do
    output, status = run_script('restore_server.sh', '2026-12-01T000000',
      SEULEMENT: 'application', ECRASER: 'application', FAUX_VERSION_CLUSTER: '18')

    expect(status).not_to be_success
    expect(output).to include('make upgrade-postgres')
    expect(touching_calls).to be_empty
    expect(docker_calls.grep(/up .*postgres/)).to be_empty
  end

  it 'nomme la correction en avant, et non make rollback, quand la version consignée précède la montée' do
    system('git', 'init', '-q', '-b', 'main', checkout, exception: true)
    write('docker-compose.yml', "services:\n  postgres:\n    image: postgres:18-alpine\n")
    system('git', '-C', checkout, 'add', 'docker-compose.yml', exception: true)
    system('git', '-C', checkout, '-c', 'user.name=spec', '-c', 'user.email=spec@example.org', 'commit', '-q', '-m', 'A', exception: true)
    head = Open3.capture2('git', '-C', checkout, 'rev-parse', 'HEAD').first.strip
    write('sauvegardes/.mise-a-jour', "ETAT=en_cours\nCOMMIT=#{head}\nSAUVEGARDE=2026-12-01T000000\n")

    output, status = run_script('restore_server.sh', '2026-12-01T000000',
      SEULEMENT: 'application', ECRASER: 'application', FAUX_EN_ROUTE: 'web worker', FAUX_EN_ATTENTE: '20261204000000')

    expect(status).to be_success, output
    expect(output).to include('corriger en avant', 'make update')
    expect(output).not_to include('make rollback ramène')
  end

  it 'laisse l’application arrêtée quand la sauvegarde porte une migration que l’arbre ne connaît pas' do
    output, status = run_script('restore_server.sh', '2026-12-01T000000',
      SEULEMENT: 'application', ECRASER: 'application', FAUX_EN_ROUTE: 'web worker', FAUX_SANS_FICHIER: '20261204000000')

    expect(status).to be_success, output
    expect(output).to include('20261204000000', 'make update')
    expect(docker_calls.grep(/compose up --detach --no-deps web/)).to be_empty
  end

  it 'refuse un export tronqué avant de rien toucher' do
    write("#{backup}/application.sql", "CREATE TABLE a (\n")

    output, status = run_script('restore_server.sh', '2026-12-01T000000', SEULEMENT: 'application', ECRASER: 'application')

    expect(status).not_to be_success
    expect(output).to include('application.sql est tronqué')
    expect(docker_calls).to be_empty
  end

  it 'refuse la restauration entière d’une sauvegarde qui ne porte pas la passerelle' do
    FileUtils.rm(path(backup, 'passerelle.sql'))

    output, status = run_script('restore_server.sh', '2026-12-01T000000', ECRASER: 'application passerelle')

    expect(status).not_to be_success
    expect(output).to include('ne porte pas la passerelle')
  end

  it 'redémarre ce qui tournait quand le schéma remis est celui de l’arbre' do
    output, status = run_script('restore_server.sh', '2026-12-01T000000',
      SEULEMENT: 'application', ECRASER: 'application', FAUX_EN_ROUTE: 'postgres web worker')

    expect(status).to be_success, output
    expect(docker_calls).to include('compose up --detach --no-deps web worker')
  end

  context 'when restoring the whole backup' do
    before do
      write('domibus/ancien', 'à effacer')
      write('nginx/conf/nginx.conf', 'configuration vivante')
      archive("#{backup}/nginx.tgz", 'conf/nginx.conf' => 'configuration sauvegardée')
      write("#{backup}/docker-compose.override.yml", 'services: {}')
    end

    def restore_whole
      run_script('restore_server.sh', '2026-12-01T000000', ECRASER: 'application passerelle', FAUX_EN_ROUTE: 'domibus')
    end

    it 'arrête la passerelle, remplace sa base, puis la redémarre' do
      restore_whole

      stop = docker_calls.index('compose stop -t 90 domibus')
      imports = docker_calls.each_index.select { |index| docker_calls[index].include?('mysql -u root') }
      expect(imports.size).to eq(2)
      expect(imports).to all(be > stop)
      expect(docker_calls.index('compose up --detach --no-deps domibus')).to be > imports.max
    end

    it 'refuse une archive de ./domibus illisible, sans rien toucher' do
      write("#{backup}/domibus.tgz", 'pas une archive')

      output, status = restore_whole

      expect(status).not_to be_success
      expect(output).to include('domibus.tgz est illisible')
      expect(docker_calls).to be_empty
      expect(File.read(path('domibus/ancien'))).to eq('à effacer')
    end

    it 'refuse un export tronqué de la passerelle, sans rien toucher' do
      write("#{backup}/passerelle.sql", "CREATE DATABASE domibus;\n")

      output, status = restore_whole

      expect(status).not_to be_success
      expect(output).to include('passerelle.sql est tronqué')
      expect(docker_calls).to be_empty
    end

    it 'remplace ./domibus par son archive, fichiers cachés compris' do
      output, status = restore_whole

      expect(status).to be_success, output
      expect(Dir.children(path('domibus'))).to contain_exactly('.configured', 'keystores')
      expect(File.read(path('domibus/keystores/gateway_keystore.p12'))).to eq('clé sauvegardée')
    end

    it 'laisse ./nginx en place, et remet l’override qui manquait' do
      restore_whole

      expect(File.read(path('nginx/conf/nginx.conf'))).to eq('configuration vivante')
      expect(File.read(path('docker-compose.override.yml'))).to eq('services: {}')
    end
  end

  it 'refuse une sauvegarde qu’il ne connaît pas' do
    output, status = run_script('restore_server.sh', 'inconnue', SEULEMENT: 'application')

    expect(status).not_to be_success
    expect(output).to include('Aucune sauvegarde sauvegardes/inconnue complète')
  end
end
