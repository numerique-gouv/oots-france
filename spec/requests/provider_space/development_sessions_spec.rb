require 'rails_helper'

RSpec.describe 'ProviderSpace::DevelopmentSessions' do
  # CA23 of OOTS-348.
  it 'opens the space without ProConnect, under the address and the SIRET it fixes' do
    stub_code_list
    agent = ProviderAgent.demonstration
    RequesterRegistration.register!(siret: agent.siret, name: 'Fournisseur de service de démonstration', agent_emails: [agent.email],
      jwks_url: 'https://demarche.example/cles', delivery_url: 'https://demarche.example/reception')

    post provider_space_development_session_path
    follow_redirect!

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css('h1').text).to eq('Fournisseur de service de démonstration')
  end

  it 'is offered on the sign-in page of the space' do
    get provider_space_root_path

    expect(response.parsed_body.css("form[action='/espace-fournisseur/session/developpement'] button").text)
      .to eq('Se connecter sans ProConnect (Dev)')
  end

  context 'when the application runs in production' do
    before do
      allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new('production'))
      Rails.application.reload_routes!
    end

    after do
      allow(Rails).to receive(:env).and_call_original
      Rails.application.reload_routes!
    end

    it 'answers the address as an unknown one, and opens nothing' do
      post '/espace-fournisseur/session/developpement'

      expect(response).to have_http_status(:not_found)
      expect(session[:provider_agent]).to be_nil
    end

    it 'offers no entry without ProConnect on the sign-in page' do
      stub_pro_connect

      get provider_space_root_path

      expect(response.body).not_to include('Se connecter sans ProConnect (Dev)')
    end

    it 'refuses in the action itself' do
      expect { ProviderSpace::DevelopmentSessionsController.new.create }.to raise_error(ActionController::RoutingError)
    end
  end
end
