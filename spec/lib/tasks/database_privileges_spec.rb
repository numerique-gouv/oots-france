require 'rails_helper'
require 'rake'

RSpec.describe 'db:privileges' do
  subject(:run) do
    task = Rake::Task['db:privileges']
    task.reenable
    task.invoke
  end

  let(:privileges) { instance_double(DatabasePrivileges) }

  before(:context) { Rails.application.load_tasks unless Rake::Task.task_defined?('db:privileges') }

  before do
    allow(Settings).to receive(:application_database_role).and_return(username: 'oots_france_app', password: 'secret')
    allow(DatabasePrivileges).to receive(:new).and_return(privileges)
  end

  def pending(answer)
    migrations = instance_double(ActiveRecord::MigrationContext, needs_migration?: answer)
    allow(ActiveRecord::Base.connection_pool).to receive(:migration_context).and_return(migrations)
  end

  it "dit à la classe qu'une migration attend, et nomme la table qui reste à couvrir" do
    pending(true)
    allow(privileges).to receive(:apply!).and_return(%w[audit_events])

    expect { run }.to output(/posé, audit_events en ajout seul\.\n.*en attente : journal_readings\./).to_stdout
    expect(DatabasePrivileges).to have_received(:new).with(anything, username: 'oots_france_app', password: 'secret',
      pending_migrations: true)
  end

  it "dit à la classe qu'aucune migration n'attend, et ne nomme rien de plus" do
    pending(false)
    allow(privileges).to receive(:apply!).and_return(DatabasePrivileges::APPEND_ONLY_TABLES)

    expect { run }.to output("Rôle oots_france_app posé, audit_events, journal_readings en ajout seul.\n").to_stdout
    expect(DatabasePrivileges).to have_received(:new).with(anything, hash_including(pending_migrations: false))
  end

  it "ne prétend aucune table en ajout seul quand aucune n'existe encore" do
    pending(true)
    allow(privileges).to receive(:apply!).and_return([])

    expect { run }.to output(/\ARôle oots_france_app posé\.\n/).to_stdout
  end
end
