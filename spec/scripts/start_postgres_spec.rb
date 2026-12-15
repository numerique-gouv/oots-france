require 'rails_helper'

RSpec.describe 'scripts/start_postgres.sh' do
  include ServerScriptSandbox

  def started
    docker_calls.grep(/(up|start) .*postgres/)
  end

  it 'démarre postgres sur l’image de l’arbre quand le cluster est de sa version' do
    output, status = run_script('start_postgres.sh')

    expect(status).to be_success, output
    expect(started).to eq(['compose up --detach --no-deps postgres'])
  end

  it 'démarre postgres sur un volume neuf' do
    output, status = run_script('start_postgres.sh', FAKE_CLUSTER_VERSION: '')

    expect(status).to be_success, output
    expect(started).to eq(['compose up --detach --no-deps postgres'])
  end

  it 'refuse, sans rien démarrer, un cluster plus ancien que l’arbre, en nommant la montée' do
    output, status = run_script('start_postgres.sh', FAKE_CLUSTER_VERSION: '18')

    expect(status).not_to be_success
    expect(output).to include('PostgreSQL 19', 'PostgreSQL 18', 'make upgrade-postgres')
    expect(started).to be_empty
  end

  it 'refuse, sans rien démarrer, un arbre en retard sur la base' do
    output, status = run_script('start_postgres.sh', FAKE_TREE_VERSION: '18', FAKE_CLUSTER_VERSION: '19')

    expect(status).not_to be_success
    expect(output).to include('en retard sur la base')
    expect(output).not_to include('make upgrade-postgres')
    expect(started).to be_empty
  end

  it 'refuse un volume qui porte deux clusters' do
    output, status = run_script('start_postgres.sh', FAKE_CLUSTER_VERSION: '18 19')

    expect(status).not_to be_success
    expect(output).to include('18 19')
    expect(started).to be_empty
  end

  context 'with --en-service' do
    it 'démarre le conteneur du cluster quand il est de sa version, sans le recréer' do
      output, status = run_script('start_postgres.sh', '--en-service', FAKE_CLUSTER_VERSION: '18',
        FAKE_RUNNING: 'postgres', FAKE_CONTAINER_MAJOR: '18')

      expect(status).to be_success, output
      expect(started).to eq(['compose start postgres'])
    end

    it 'recrée postgres sur l’image de la version du cluster, jamais sur celle de l’arbre' do
      output, status = run_script('start_postgres.sh', '--en-service', FAKE_CLUSTER_VERSION: '18',
        FAKE_RUNNING: 'postgres', FAKE_CONTAINER_MAJOR: '19')

      expect(status).to be_success, output
      expect(started).to contain_exactly(match(/\Acompose -f docker-compose.yml -f \S+ up --detach --no-deps postgres\z/))
    end

    it 'garde le docker-compose.override.yml du serveur en recréant postgres' do
      write('docker-compose.override.yml', 'services: {}')

      output, status = run_script('start_postgres.sh', '--en-service', FAKE_CLUSTER_VERSION: '18')

      expect(status).to be_success, output
      expect(started).to contain_exactly(
        match(/\Acompose -f docker-compose.yml -f docker-compose.override.yml -f \S+ up --detach --no-deps postgres\z/)
      )
    end
  end
end
