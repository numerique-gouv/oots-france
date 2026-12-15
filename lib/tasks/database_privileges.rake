namespace :db do
  desc 'Pose le rôle applicatif restreint : lecture et écriture partout, sauf la réécriture du journal'
  task privileges: :environment do
    role = Settings.application_database_role

    if role.nil?
      puts 'Aucun rôle applicatif configuré : les processus se connectent en propriétaire.'
      next
    end

    pending_migrations = ActiveRecord::Base.connection_pool.migration_context.needs_migration?
    protected_tables = ActiveRecord::Base.with_connection do |connection|
      DatabasePrivileges.new(connection, **role, pending_migrations:).apply!
    end

    covered = ", #{protected_tables.join(', ')} en ajout seul" if protected_tables.any?
    puts "Rôle #{role[:username]} posé#{covered}."

    absent = DatabasePrivileges::APPEND_ONLY_TABLES - protected_tables
    next if absent.empty?

    puts "Tables en ajout seul absentes, des migrations étant en attente : #{absent.join(', ')}. " \
         'Le passage de rails db:privileges qui suit les migrations les couvrira.'
  end
end
