require 'rails_helper'

RSpec.describe RequesterKeySet do
  # OOTS-403: the address is the service provider's own, and may carry a secret
  # in its path or its query.
  describe '.reading' do
    let(:url) { 'https://mairie.example/oots/cles?cle=s3cr3t' }

    def refusal_for(error)
      described_class.reading(url) { raise error }
    rescue UnusableKeySetError => e
      e
    end

    it 'hands back the key set read' do
      expect(described_class.reading(url) { :key_set }).to eq(:key_set)
    end

    it 'says a body that is not JSON' do
      expect(refusal_for(JSON::ParserError.new('unexpected token')).message)
        .to eq("le jeu de clés que l'inscription déclare n'est pas un document JSON")
    end

    it 'says a status by the host and the status alone, and keeps no cause' do
      refusal = refusal_for(Faraday::ResourceNotFound.new("the server responded with status 404 for GET #{url}", { status: 404 }))

      expect(refusal.message).to eq("l'adresse des clés que l'inscription déclare, sur mairie.example, a répondu 404")
      expect(refusal.cause).to be_nil
    end

    it 'says an address that did not answer by the host and the transport error' do
      expect(refusal_for(Faraday::ConnectionFailed.new('execution expired')).message)
        .to eq("l'adresse des clés que l'inscription déclare, sur mairie.example, n'a pas répondu : execution expired")
    end

    it 'keeps what a redirection or an internal host already says without the address' do
      expect(refusal_for(RedirectionError.new('redirigée', { status: 302 })).message).to eq('redirigée')
      expect(refusal_for(InternalHostError.new('interne')).message).to eq('interne')
      expect(refusal_for(AbandonedReadingError.new('abandonnée')).message).to eq('abandonnée')
    end
  end
end
