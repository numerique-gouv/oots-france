# language: fr
@bout_en_bout
Fonctionnalité: Récupérer son diplôme sur le portail belge simulé, à travers la passerelle

  Un visiteur du site public joue le portail belge simulé de /demonstration : un diplômé français y demande la reconnaissance de ses qualifications en Belgique. Il s'identifie auprès du faux FranceConnect+ en saisissant une identité française, demande son diplôme sur la carte laissée sur la France, l'accepte sur l'espace de prévisualisation de la France et dépose son dossier. La requête part sous le requêteur propre au portail belge simulé, et la France y répond par son document de test.

  Ils demandent une vraie passerelle Domibus, les vrais annuaires européens et le faux FranceConnect+ que la pile lance à côté d'elle. docs/test_e2e.md dit comment les jouer.

  Contexte:
    Étant donné un faux FranceConnect+ lancé à côté du scénario
    Et un visiteur sans session de l'espace d'administration

  Scénario: le diplômé français fait récupérer son diplôme auprès de la France et dépose son dossier
    Quand le visiteur ouvre le portail belge simulé depuis /demonstration
    Et que le visiteur s'identifie sur le portail belge simulé en saisissant une identité française
    Alors le visiteur arrive sur le formulaire du portail belge simulé
    Quand le visiteur remplit le formulaire et choisit de faire récupérer son diplôme
    Et que le visiteur demande son diplôme sur la carte du formulaire
    Alors le journal des échanges contient le départ de la requête, envoyée par le portail belge simulé vers la France
    Quand le visiteur suit le lien que la carte du formulaire lui présente vers l'espace de prévisualisation
    Et que l'usager s'identifie sur l'espace de prévisualisation sous la même identité française
    Et que l'usager choisit "Utiliser ce document dans ma démarche" et valide son choix
    Et que le visiteur est ramené au formulaire du portail belge simulé
    Alors la carte du formulaire affiche "Document récupéré avec succès"
    Quand le visiteur dépose son dossier
    Alors la page du dossier déposé dit que le diplôme a été récupéré par OOTS
