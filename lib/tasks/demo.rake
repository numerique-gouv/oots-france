namespace :demo do
  desc 'Inscrit, ou remet, les deux entrées de la démarche de démonstration parmi les fournisseurs de service'
  task register: :environment do
    Demo::Registrations.register!(**PublicAddress.demo_registration(Demo::Registrations.address)).each do |registration|
      puts "Démarche de démonstration inscrite sous #{registration.siret} (#{registration.name}), " \
           "origine #{registration.origins.join(', ')}, clés à #{registration.jwks_url}."
    end
  end
end
