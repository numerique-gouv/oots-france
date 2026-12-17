# language: fr
@bout_en_bout
Fonctionnalité: Identifier l'usager de la démarche de démonstration par la cinématique européenne

  L'administrateur tient ici le rôle d'un usager danois qui ouvre la démarche
  "00" : il choisit la version OOTS de la démarche de démonstration,
  part de sa page d'accueil, passe par FranceConnect+ et la passerelle eIDAS, choisit son pays et une
  identité de test, consent à la transmission de ses données, puis revient sur
  la page des justificatifs, identifié.

  La suite ne traverse pas le vrai FranceConnect+ mais le faux FranceConnect+
  qu'elle lance à côté des scénarios, parce que le bac à sable de
  FranceConnect+ ne répond qu'à un déploiement joignable. La démarche ne fait pas la différence : elle ne
  connaît FranceConnect+ que par son document de découverte. docs/test_e2e.md
  dit ce que ce faux reproduit et ce qu'il laisse à la suite unitaire.

  Contexte:
    Étant donné un faux FranceConnect+ lancé à côté du scénario
    Et l'administrateur de démonstration connecté à l'espace d'administration

  Scénario: un usager danois s'identifie et retrouve son identité sur la page des justificatifs
    Quand l'administrateur ouvre la démarche de démonstration
    Et que l'administrateur choisit la version "OOTS 2.0"
    Et que l'administrateur choisit la démarche "00"
    Et qu'il choisit le bouton du faux FranceConnect+
    Alors l'administrateur arrive sur la page de choix du pays
    Quand l'administrateur choisit le pays "DK"
    Et que l'administrateur choisit l'identité de test "dk-substantial"
    Et que l'administrateur consent à la transmission de ses données
    Alors l'administrateur arrive sur la page des justificatifs
    Et la page affiche "Nom" : "Sørensen"
    Et la page affiche "Prénom(s)" : "Freja Marie"
    Et la page affiche "Date de naissance" : "2001-04-17"
    Et la page affiche le niveau de garantie "Substantial"
    Et la page affiche "Sexe" : "Femme"
    Et la page affiche "Lieu de naissance" : "Aarhus"
    Et la page affiche l'identité sans aucun champ de saisie
    Et la page n'affiche pas le pseudonyme que FranceConnect+ a donné à l'usager

  Scénario: le niveau de garantie affiché est celui que l'usager a atteint
    Quand l'administrateur choisit la version "OOTS 2.0"
    Et que l'administrateur choisit la démarche "00"
    Et que l'administrateur s'identifie avec l'identité de test "dk-high"
    Alors la page affiche le niveau de garantie "High"
    Et la page n'affiche ni le sexe ni le lieu de naissance

  Scénario: une rotation des clés de signature de FranceConnect+ n'empêche pas l'identification
    Quand le faux FranceConnect+ change de clé de signature
    Et que l'administrateur choisit la version "OOTS 2.0"
    Et que l'administrateur choisit la démarche "00"
    Et que l'administrateur s'identifie avec l'identité de test "dk-substantial"
    Alors l'administrateur arrive sur la page des justificatifs
    Et la page affiche "Nom" : "Sørensen"

  Scénario: se déconnecter ferme aussi la session FranceConnect+
    Quand l'administrateur choisit la version "OOTS 2.0"
    Et que l'administrateur choisit la démarche "00"
    Et que l'administrateur s'identifie avec l'identité de test "dk-substantial"
    Et qu'il se déconnecte de l'espace d'administration
    Alors FranceConnect+ le ramène sur la page de déconnexion de la démarche
    Quand il se reconnecte à l'espace d'administration
    Et qu'il ouvre la page des justificatifs de la démarche
    Alors l'administrateur arrive sur l'écran du choix de la version, sans identité

  Scénario: se déconnecter de FranceConnect+ laisse l'administrateur dans l'espace d'administration
    Quand l'administrateur choisit la version "OOTS 2.0"
    Et que l'administrateur choisit la démarche "00"
    Et que l'administrateur s'identifie avec l'identité de test "dk-substantial"
    Et qu'il se déconnecte de FranceConnect+
    Alors FranceConnect+ le ramène sur l'accueil de la démarche, qui affiche "Votre session FranceConnect+ est fermée"
    Quand il ouvre la page des justificatifs de la démarche
    Alors l'administrateur arrive sur l'écran du choix de la version, sans identité

  Scénario: se déconnecter de FranceConnect+ depuis l'écran du choix de la version ramène à l'accueil de la démarche jouée
    Quand l'administrateur choisit la version "OOTS 2.0"
    Et que l'administrateur choisit la démarche "00"
    Et que l'administrateur s'identifie avec l'identité de test "dk-substantial"
    Et que l'administrateur ouvre la démarche de démonstration
    Alors la ligne du fil d'Ariane affiche le bouton de déconnexion de FranceConnect+ au nom de "Freja Marie Sørensen"
    Quand il se déconnecte de FranceConnect+
    Alors FranceConnect+ le ramène sur l'accueil de la démarche, qui affiche "Votre session FranceConnect+ est fermée"
    Quand il ouvre la page des justificatifs de la démarche
    Alors l'administrateur arrive sur l'écran du choix de la version, sans identité
