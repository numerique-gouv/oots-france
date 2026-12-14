namespace :demo do
  desc 'Inscrit, ou remet, les deux entrées de la démarche de démonstration parmi les fournisseurs de service'
  task register: :environment do
    Demo::Registrations.register!.each do |registration|
      puts "Démarche de démonstration inscrite sous #{registration.siret} (#{registration.name}), " \
           "origine #{registration.origins.join(', ')}, clés à #{registration.jwks_url}."
    end
  end
end
