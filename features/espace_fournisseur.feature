# language: fr
Fonctionnalité: Modifier son raccordement dans l'espace du fournisseur de service

  Un utilisateur ProConnect que l'équipe OOTS-France a nommé sur l'inscription d'un fournisseur de service y lit son inscription, puis y modifie par « Modifier » les origines du portail, l'adresse des clés, l'adresse de réception et la dispense de prévisualisation de chaque démarche ; la demande suivante du portail lit l'inscription telle qu'il l'a enregistrée. Les scénarios entrent sans ProConnect, par le bouton que le développement et les tests seuls offrent.

  Contexte:
    Étant donné un fournisseur de service inscrit pour les démarches "T1" et "T3", qui nomme l'utilisateur ProConnect nommé de démonstration

  Scénario: un utilisateur ProConnect nommé déclare une origine et une dispense, que la demande suivante du portail lit
    Quand l'utilisateur ProConnect nommé de démonstration ouvre l'espace du fournisseur de service
    Et qu'il choisit de modifier son raccordement
    Et qu'il ajoute l'origine "https://recette.demarche-exemple.gouv.fr"
    Et qu'il dispense la démarche "T1" de prévisualisation, sur la base légale "Décret de test, article 4"
    Et qu'il envoie le formulaire
    Alors la page affiche "Raccordement enregistré. Il s'applique dès votre prochaine demande."
    Et l'espace du fournisseur de service affiche l'origine "https://recette.demarche-exemple.gouv.fr", sans aucun champ
    Et la demande suivante du portail est dispensée de prévisualisation pour la démarche "T1" seule
    Et l'inscription du fournisseur de service contient l'origine "https://recette.demarche-exemple.gouv.fr"

  Scénario: un utilisateur ProConnect dont l'adresse est retirée de l'inscription n'est plus nommé
    Quand l'utilisateur ProConnect nommé de démonstration ouvre l'espace du fournisseur de service
    Et que l'équipe retire son adresse de l'inscription
    Et qu'il ouvre de nouveau l'espace du fournisseur de service
    Alors la page affiche "Vous n'êtes pas nommé pour ce fournisseur de service"
