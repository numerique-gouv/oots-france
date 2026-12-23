module Admin
  # « Afficher un message d'erreur explicite », « Donner une solution aux utilisateurs bloqués » —
  # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/restriction_acces
  class RestrictedAccessController < BaseController
    def show
      render status: :forbidden
    end
  end
end
