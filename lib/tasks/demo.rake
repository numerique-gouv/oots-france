namespace :demo do
  desc "Inscrit, ou remet, les entrées de la démarche de démonstration et la démarche d'exemple parmi les fournisseurs de service"
  task register: :environment do
    Demo::Registrations.register!(**PublicAddress.demo_registration(Demo::Registrations.address)).each do |registration|
      puts "Fournisseur de service inscrit sous #{registration.siret} (#{registration.name}), " \
           "origine #{registration.origins.join(', ')}, clés à #{registration.jwks_url}."
    end
  end
end
