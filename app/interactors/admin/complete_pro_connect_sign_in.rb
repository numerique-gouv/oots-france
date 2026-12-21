module Admin
  # The return from ProConnect to the console: the agent it identifies, and
  # whether the console admits them.
  #
  # The refusal of an agent whose address is neither in an admitted domain nor
  # invited is a failure of its own — the sign-in did verify, and the agent is
  # told nominally why they are turned away — which carries the ID Token, so
  # that their ProConnect session can be ended with it.
  class CompleteProConnectSignIn < ApplicationInteractor
    include VerifiesProConnectReturn

    def call
      admit(Agent.new(email: verified_claims.fetch('email')))
    rescue ProConnectError, Faraday::Error => e
      refuse(e.message)
    end

    private

    def entrance = ProConnectEntrance::CONSOLE

    # ProConnect filters nothing: « c'est à vous de vérifier si l'utilisateur
    # authentifié a le droit d'accéder à votre service », after the claims are
    # verified and on the server.
    # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/restriction_acces
    def admit(agent)
      context.agent = agent
      return if agent.admitted?

      fail_with_error(:agent_refused, errors: [agent.email], email: agent.email, domain: agent.domain,
        id_token: context.id_token)
    end
  end
end
