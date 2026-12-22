# language: fr
@bout_en_bout
Fonctionnalité: Récupérer son diplôme sur la démarche d'exemple, à travers la passerelle

  Un visiteur du site public joue la démarche d'exemple de /demonstration : le portail d'une DREETS fictive où un diplômé à l'étranger demande la reconnaissance de ses qualifications. Il s'identifie auprès du faux FranceConnect+, fait récupérer son diplôme par la carte de demande que le portail pose, l'accepte sur l'espace de prévisualisation, dépose son dossier et ouvre le diplôme depuis la page du dossier déposé. La requête part sous le requêteur propre à la démarche d'exemple.

  Ils demandent une vraie passerelle Domibus, les vrais annuaires européens et le faux FranceConnect+ que la pile lance à côté d'elle. docs/test_e2e.md dit comment les jouer.

  Contexte:
    Étant donné un faux FranceConnect+ lancé à côté du scénario
    Et un visiteur sans session de l'espace d'administration

  Scénario: le visiteur fait récupérer son diplôme, dépose son dossier et ouvre le diplôme
    Quand le visiteur ouvre la démarche d'exemple depuis /demonstration
    Et que le visiteur s'identifie sur la démarche d'exemple avec l'identité de test "dk-substantial"
    Alors le visiteur arrive sur le formulaire de la démarche d'exemple
    Quand le visiteur remplit le formulaire et choisit de faire récupérer son diplôme
    Et que le visiteur choisit la France sur la carte du formulaire
    Et que le visiteur demande son diplôme sur la carte du formulaire
    Alors le journal des échanges contient le départ de la requête, envoyée par la démarche d'exemple
    Quand le visiteur suit le lien que la carte du formulaire lui présente vers l'espace de prévisualisation
    Et que l'usager s'identifie sur l'espace de prévisualisation avec l'identité de test "dk-substantial"
    Et que l'usager choisit "Utiliser ce document dans ma démarche" et valide son choix
    Et que le visiteur est ramené au formulaire de la démarche d'exemple
    Alors la carte du formulaire affiche "Document récupéré avec succès"
    Quand le visiteur dépose son dossier
    Alors la page du dossier déposé dit que le diplôme a été récupéré par OOTS
    Et le lien du diplôme récupéré ouvre le justificatif que la passerelle a reçu
