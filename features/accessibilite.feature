# language: fr
@javascript
Fonctionnalité: Contrôler l'accessibilité des pages du site dans un navigateur

  Chaque scénario ouvre une page du site public, de l'espace de prévisualisation ou de l'espace d'administration, puis y fait passer axe-core sur les règles des niveaux A et AA de WCAG 2.1 : une règle enfreinte fait échouer le scénario, qui nomme la règle et chaque élément en cause. Ce contrôle ne remplace pas un audit : docs/espace_administration.md dit ce qui reste à vérifier à la main.

  Ils demandent un navigateur sans tête, et rien de plus : ni passerelle, ni annuaire réel. docs/test_e2e.md les situe parmi les configurations de la suite.

  Contexte:
    Étant donné le faux FranceConnect+ déclaré par la France

  Scénario: l'accueil du site ne présente aucune violation
    Quand un visiteur ouvre l'accueil du site
    Alors l'accueil du site s'affiche
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: la page des justificatifs disponibles ne présente aucune violation
    Étant donné une copie des annuaires de production
    Quand un visiteur ouvre la page des justificatifs disponibles
    Alors la page des justificatifs disponibles affiche la copie des annuaires
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: la page du raccordement ne présente aucune violation
    Quand un visiteur ouvre la page du raccordement
    Alors la page du raccordement s'affiche
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: la page des développeurs ne présente aucune violation
    Quand un visiteur ouvre la page des développeurs
    Alors la page des développeurs s'affiche
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: le guide d'intégration ne présente aucune violation
    Quand un visiteur ouvre le guide d'intégration
    Alors le guide d'intégration s'affiche
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: l'écran du choix de la version, sur la version publique de la démarche de démonstration, ne présente aucune violation
    Quand un visiteur ouvre la version publique de la démarche de démonstration
    Alors l'écran du choix de la version s'affiche
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: l'accueil de la démarche d'exemple ne présente aucune violation
    Quand un visiteur ouvre la démarche d'exemple
    Alors l'accueil de la démarche d'exemple s'affiche
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: le formulaire de la démarche d'exemple ne présente aucune violation
    Étant donné un visiteur identifié sur la démarche d'exemple
    Alors le formulaire de la démarche d'exemple s'affiche
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: l'accueil du portail belge simulé ne présente aucune violation
    Quand un visiteur ouvre le portail belge simulé
    Alors l'accueil du portail belge simulé s'affiche
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: le formulaire du portail belge simulé ne présente aucune violation
    Étant donné un visiteur identifié sur le portail belge simulé
    Alors le formulaire du portail belge simulé s'affiche
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: l'espace de prévisualisation ne présente aucune violation
    Étant donné un espace de prévisualisation pour un type que la France montre sans nouvelle identification
    Quand l'usager ouvre cet espace de prévisualisation
    Alors l'espace de prévisualisation propose d'utiliser le document ou non
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: l'espace de prévisualisation qui dit qu'un choix manque ne présente aucune violation
    Étant donné un espace de prévisualisation pour un type que la France montre sans nouvelle identification
    Quand l'usager ouvre cet espace de prévisualisation
    Et qu'il envoie le choix sans en avoir fait aucun
    Alors l'espace de prévisualisation dit qu'un choix manque
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  @allow-rescue
  Scénario: la page d'une adresse que le site ne sert pas ne présente aucune violation
    Étant donné un déploiement qui affiche ses pages d'erreur au visiteur
    Quand un visiteur ouvre une adresse que le site ne sert pas
    Alors la page "Page non trouvée" du site s'affiche
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: la page de connexion de l'espace d'administration ne présente aucune violation
    Quand un visiteur ouvre le journal des événements
    Alors la page de connexion s'affiche
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: l'accueil de l'espace d'administration ne présente aucune violation
    Étant donné un utilisateur ProConnect connecté à l'espace d'administration
    Quand l'utilisateur ProConnect ouvre l'accueil de l'espace d'administration
    Alors l'accueil de l'espace d'administration s'affiche
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: le journal des événements ne présente aucune violation
    Étant donné un administrateur connecté à l'espace d'administration
    Et un échange en échec avec l'Allemagne
    Et une réponse à l'issue inconnue
    Quand l'administrateur ouvre le journal des événements
    Alors le journal des événements s'affiche
    Et le journal affiche les événements de l'échange allemand
    Et le journal affiche la réponse à l'issue inconnue
    Et axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: le formulaire d'une démarche française, liste des codes ouverte, ne présente aucune violation
    Étant donné un administrateur connecté à l'espace d'administration
    Et un Evidence Broker qui publie le catalogue des exigences
    Quand l'administrateur ouvre le formulaire d'une démarche française
    Et il ouvre la liste des codes de démarche
    Alors axe-core ne relève sur la page aucune violation des niveaux A et AA de WCAG 2.1
