require 'rails_helper'

# OOTS-414: what a machine reads is named in English, what a person opens and
# what a third party registered keeps its French address.
RSpec.describe 'config/routes.rb' do
  def routed?(verb, path)
    Rails.application.routes.recognize_path(path, method: verb).present?
  rescue ActionController::RoutingError
    false
  end

  it 'does not route the French addresses of the contract, the card and the fake portal (CA2)' do
    {
      post: %w[/api/v1/demandes /api/v1/demandes/e/previsualisation /carte/v1/demande /carte/v1/reprise /carte/v1/etat /carte/v1/previsualisation
               /faux_portail/jeton /faux_portail/document /admin/demo/v2.0/T1/cartes/00000000-0000-0000-0000-000000000000/jeton],
      get: %w[/auth/cles_publiques /demo/auth/cles_publiques /carte/v1 /api/v1/demandes/e /api/v1/demandes/e/document
              /faux_portail],
      patch: %w[/carte/v1/pays /carte/v1/combinaison /carte/v1/classification_fournisseur],
    }.each do |verb, paths|
      paths.each { |path| expect(routed?(verb, path)).to be(false), "#{verb} #{path}" }
    end
  end

  it 'routes the English ones' do
    { post: %w[/api/v1/evidence_requests /api/v1/evidence_requests/e/preview],
      get: %w[/auth/public_keys /demo/auth/public_keys /card/v1 /api/v1/evidence_requests/e/document] }.each do |verb, paths|
      paths.each { |path| expect(routed?(verb, path)).to be(true), "#{verb} #{path}" }
    end
  end

  it 'keeps the addresses of the pages a person opens (CA13)' do
    %w[/developpeurs /raccorder /espace-fournisseur /justificatifs_disponibles]
      .each { |path| expect(routed?(:get, path)).to be(true), path }
    expect(routed?(:post, '/admin/demo/v2.0/T1/cartes')).to be(true)
    expect(routed?(:post, '/admin/demo/v2.0/T1/cards/00000000-0000-0000-0000-000000000000/token')).to be(true)
  end

  # OOTS-518: the French declaration is withdrawn while its workstream is paused.
  it 'routes nothing under the French declaration of the console' do
    %w[/admin/declaration /admin/declaration/exigences /admin/declaration/demarches /admin/declaration/soumissions/1]
      .each { |path| expect(routed?(:get, path)).to be(false), path }
  end

  # CA14: renaming one would cost a fresh declaration at FranceConnect+ or ProConnect.
  it 'keeps the eight addresses declared to FranceConnect+ and ProConnect, under English actions' do
    {
      '/demo/franceconnect/cles_publiques' => 'france_connect#public_keys',
      '/demo/franceconnect/retour_connexion' => 'france_connect#login_callback',
      '/demo/franceconnect/retour_deconnexion' => 'france_connect#logout_callback',
      '/previsualisation_franceconnect/retour_connexion' => 'preview_identifications#login_callback',
      '/admin/proconnect/retour_connexion' => 'admin/pro_connect#login_callback',
      '/admin/proconnect/retour_deconnexion' => 'admin/pro_connect#logout_callback',
      '/espace-fournisseur/proconnect/retour_connexion' => 'provider_space/pro_connect#login_callback',
      '/espace-fournisseur/proconnect/retour_deconnexion' => 'provider_space/pro_connect#logout_callback',
    }.each do |path, action|
      routed = Rails.application.routes.recognize_path(path)

      expect("#{routed[:controller]}##{routed[:action]}").to eq(action)
    end
  end
end
