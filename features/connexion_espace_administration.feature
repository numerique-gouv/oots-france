# language: fr
Fonctionnalité: Se connecter à l'espace d'administration

  L'espace d'administration est réservé aux utilisateurs ProConnect dont l'adresse est dans un domaine admis, ou que l'équipe OOTS-France a invitée. Chacune de ses pages demande de se connecter, y compris le tableau de bord des jobs. Tout utilisateur ProConnect connecté lit la déclaration française et les annuaires, et joue la démarche de démonstration ; le journal des événements, le tableau de bord des jobs et les points d'accès sont réservés aux administrateurs que l'équipe OOTS-France a nommés. Les scénarios jouent ProConnect eux-mêmes et ne sortent pas vers le réseau : docs/test_e2e.md dit comment.

  Scénario: sans connexion, le journal des événements n'est pas lisible
    Étant donné un échange en échec avec l'Allemagne
    Quand un visiteur ouvre le journal des événements
    Alors la page de connexion propose de s'identifier avec ProConnect
    Et la page n'affiche pas l'échange allemand

  Scénario: sans connexion, le tableau de bord des jobs n'est pas lisible
    Quand un visiteur ouvre le tableau de bord des jobs
    Alors la page de connexion propose de s'identifier avec ProConnect

  Scénario: une adresse hors des domaines admis n'ouvre pas l'espace d'administration
    Quand un utilisateur ProConnect s'identifie par ProConnect avec l'adresse "agent@exemple.fr"
    Alors la page de connexion dit que l'adresse "agent@exemple.fr" n'est pas admise
    Quand il ouvre le journal des événements
    Alors la page de connexion s'affiche

  Scénario: une adresse invitée n'ouvre que la déclaration française, les annuaires et la démarche
    Étant donné l'adresse "partenaire@exemple.fr" invitée
    Quand l'invité s'identifie par ProConnect avec l'adresse "partenaire@exemple.fr"
    Alors la page offre les tuiles "Déclaration française et Annuaires centraux et Démarche de démonstration"
    Quand l'utilisateur ProConnect ouvre l'accueil des annuaires
    Alors la page n'offre pas la carte des points d'accès
    Quand l'utilisateur ProConnect ouvre "le journal des événements" par son adresse
    Alors la page dit qu'elle est réservée aux administrateurs nommés

  Scénario: une adresse invitée deux fois, dans deux casses, n'est invitée qu'une fois
    Étant donné l'adresse "Partenaire@Exemple.fr" invitée
    Et l'adresse "Partenaire@Exemple.fr" invitée
    Quand l'invité s'identifie par ProConnect avec l'adresse "partenaire@exemple.fr"
    Alors la page offre les tuiles "Déclaration française et Annuaires centraux et Démarche de démonstration"
    Et l'adresse "partenaire@exemple.fr" n'est invitée qu'une fois

  Scénario: un invité dont l'invitation est retirée est renvoyé à la connexion, puis refusé
    Étant donné l'adresse "partenaire@exemple.fr" invitée
    Et que l'invité s'identifie par ProConnect avec l'adresse "partenaire@exemple.fr"
    Quand l'invitation de l'adresse "partenaire@exemple.fr" est retirée
    Et que l'utilisateur ProConnect ouvre l'accueil de l'espace d'administration
    Alors la page de connexion dit "Cette page demande une connexion."
    Et le navigateur n'est pas passé par la fin de session de ProConnect
    Quand l'invité s'identifie par ProConnect avec l'adresse "partenaire@exemple.fr"
    Alors le navigateur est passé par la fin de session de ProConnect
    Et la page de connexion dit que l'adresse "partenaire@exemple.fr" n'est pas admise

  Scénario: une identification que ProConnect refuse n'ouvre pas l'espace d'administration
    Étant donné que ProConnect refuse la prochaine identification
    Quand l'administrateur s'identifie par ProConnect
    Alors la page de connexion dit "La connexion par ProConnect n'a pas abouti. Réessayez."

  Scénario: se déconnecter ferme l'espace d'administration
    Étant donné un administrateur connecté à l'espace d'administration
    Quand l'administrateur se déconnecte
    Alors la page de connexion dit "Vous êtes déconnecté."
    Quand il ouvre le journal des événements
    Alors la page de connexion s'affiche

  Scénario: un utilisateur ProConnect que personne n'a nommé administrateur ne se voit offrir que la déclaration française, les annuaires et la démarche
    Étant donné un utilisateur ProConnect connecté à l'espace d'administration
    Quand l'utilisateur ProConnect ouvre l'accueil de l'espace d'administration
    Alors la page offre les tuiles "Déclaration française et Annuaires centraux et Démarche de démonstration"
    Et l'en-tête offre les liens "Annuaires et Démo" seulement
    Quand l'utilisateur ProConnect ouvre l'accueil des annuaires
    Alors la page n'offre pas la carte des points d'accès
    Quand l'utilisateur ProConnect ouvre l'écran du choix de la version de la démarche
    Alors l'écran du choix de la version affiche les cartes "OOTS 2.0" puis "OOTS 1.2"

  Plan du scénario: un utilisateur ProConnect que personne n'a nommé administrateur est refusé sur <page>
    Étant donné un échange en échec avec l'Allemagne
    Et un utilisateur ProConnect connecté à l'espace d'administration
    Quand l'utilisateur ProConnect ouvre "<page>" par son adresse
    Alors la page dit qu'elle est réservée aux administrateurs nommés
    Et la page n'affiche pas l'échange allemand

    Exemples:
      | page                           |
      | le journal des événements      |
      | la fiche de l'échange allemand |
      | la recherche par personne      |
      | le tableau de bord des jobs    |
      | la page des points d'accès     |

  Scénario: un utilisateur ProConnect que personne n'a nommé administrateur ne lance pas de test de connectivité
    Étant donné un utilisateur ProConnect connecté à l'espace d'administration
    Quand l'utilisateur ProConnect demande un test de connectivité par son adresse
    Alors la page dit qu'elle est réservée aux administrateurs nommés
    Et aucun test de connectivité n'est enregistré

  Scénario: un utilisateur ProConnect nommé administrateur en cours de session lit le journal sans se reconnecter
    Étant donné un utilisateur ProConnect connecté à l'espace d'administration
    Quand son adresse est nommée administrateur
    Et que l'utilisateur ProConnect ouvre le journal des événements
    Alors le journal des événements s'affiche
    Et l'en-tête offre les liens "Annuaires, Journal, Jobs et Démo" seulement
    Quand l'utilisateur ProConnect ouvre l'accueil des annuaires
    Alors la page offre la carte des points d'accès
