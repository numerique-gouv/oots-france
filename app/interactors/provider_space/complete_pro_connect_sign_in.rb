module ProviderSpace
  # The return from ProConnect to the service provider's space: the agent it
  # identifies, by their address and the SIRET ProConnect ties them to. It
  # refuses only a return that does not verify or carries no SIRET: whether the
  # SIRET is registered and the agent named on it is read again at every page,
  # and the page says which.
  class CompleteProConnectSignIn < ApplicationInteractor
    include VerifiesProConnectReturn

    def call
      claims = verified_claims

      context.provider_agent = ProviderAgent.new(email: claims.fetch('email'), siret: siret(claims))
    rescue ProConnectError, Faraday::Error => e
      refuse(e.message)
    end

    private

    def entrance = ProConnectEntrance::PROVIDER_SPACE

    # « string, 14 chiffres sans espace », and always transmitted: one that is
    # missing or otherwise shaped refuses the sign-in, the space having no
    # registration to look it up by.
    # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/donnees_fournies
    def siret(claims)
      siret = claims['siret']
      return siret if siret.is_a?(String) && siret.match?(RequesterRegistration::SIRET)

      refuse(I18n.t('interactors.provider_space.complete_pro_connect_sign_in.no_siret'))
    end
  end
end
